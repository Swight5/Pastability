import AppKit
import ApplicationServices
import Foundation
import Observation
import os
import PastabilityCore
import ServiceManagement
import UniformTypeIdentifiers

enum GalleryViewMode: String, CaseIterable, Identifiable {
    case coverFlow
    case gallery
    case list

    var id: String { rawValue }
    var title: String {
        switch self {
        case .coverFlow: "Carousel"
        case .gallery: "Grid"
        case .list: "List"
        }
    }
    var symbol: String {
        switch self {
        case .coverFlow: "rectangle.portrait.on.rectangle.portrait.angled"
        case .gallery: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}

enum IslandTab: String, CaseIterable {
    case history
    case snippets
}

enum StudioSection {
    case clips
    case snippets
    case insights
}

/// The two places clips are shown. Each can host the transform picker.
enum Surface {
    case island
    case studio
}

enum SettingsTab: Int, CaseIterable {
    case general, look, keyboard, capture, privacy, plan, about

    var title: String {
        switch self {
        case .general: "General"
        case .look: "Look"
        case .keyboard: "Keyboard"
        case .capture: "Capture"
        case .privacy: "Privacy"
        case .plan: "Plan"
        case .about: "About"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .look: "paintpalette"
        case .keyboard: "keyboard"
        case .capture: "text.viewfinder"
        case .privacy: "hand.raised"
        case .plan: "checkmark.seal"
        case .about: "info.circle"
        }
    }
}

enum ActivityBannerState: Equatable {
    case idle
    case processing(label: String, symbol: String)
    case completed(label: String, symbol: String)
}

struct UndoSnapshot {
    let label: String
    var restoredItems: [ClipItem] = []
    var restoredSnippet: SnippetItem?
    var restoredPin: (pin: ColorPin, index: Int)?
}

struct TimelineSection: Identifiable {
    let title: String
    let matches: [SearchMatch]
    var id: String { title }
}

@Observable
final class PastabilityController {
    private static let logger = Logger(subsystem: "com.pastability.app", category: "Controller")

    let store: LocalVaultStore
    private let ocrService = VisionOCRService()
    let toastHUD = ToastHUD()

    // Core persisted data
    var items: [ClipItem] = []
    var snippets: [SnippetItem] = []
    var workspaces: [WorkspaceItem] = []
    /// Colors you pinned or mixed.
    var colors = ColorCollection()
    var settings: PastabilitySettings
    var isPaused: Bool = false
    var isCapturingOCR: Bool = false
    @ObservationIgnored var isPickingColor = false
    let wall = ColorWallModel()

    // Active Workspace & Search / Gallery controls
    var activeWorkspaceID: UUID? = nil
    var searchQuery: String = ""
    var selectedFilter: ClipKind? = nil
    var pinnedOnly: Bool = false
    var dateRange: DateRangeFilter = .allTime
    var sortOrder: ClipSortOrder = .newest
    var activeTagFilter: String? = nil
    var viewMode: GalleryViewMode = .gallery
    var studioSection: StudioSection = .clips

    // Shelf state (the shelf is called the island in older code)
    var shelfLayout = ShelfLayout.preview
    /// The selected clip is open at full size inside the shelf.
    var shelfDetailOpen: Bool = false
    /// Something is being dragged over the shelf from another app.
    var incomingDrag: IncomingDrag? = nil
    var isDraggingOut: Bool = false
    /// What is being dragged right now, as macOS shares it between apps.
    @ObservationIgnored var dragPasteboard = NSPasteboard(name: .drag)
    /// Set while the shelf was opened for typing. Counts requests, so asking again moves the cursor back to search.
    var shelfTypingRequest: Int?
    /// The saved clip that is on the clipboard right now, if any.
    private(set) var clipboardItemID: UUID? = nil
    var islandTab: IslandTab = .history
    /// The shelf shows every gallery as a stack instead of the clips in one.
    var shelfShowsGalleries: Bool = false
    var centeredGallery: ClipGallery? = nil
    var selectedSnippetID: UUID? = nil
    var islandIsExpanded: Bool = false
    var islandPinnedOpen: Bool = false
    var qrPreviewClipID: UUID? = nil
    var revealedSecretIDs: Set<UUID> = []

    // Inline composers
    var showingNewSnippetComposer: Bool = false
    var newSnippetTitle: String = ""
    var newSnippetKeyword: String = ""
    var newSnippetBody: String = ""
    var showingNewWorkspaceComposer: Bool = false
    var newWorkspaceName: String = ""
    var newWorkspaceColorHex: String = "#2473D8"
    var newWorkspaceSticker: Doodle = .folder
    var showingQuickNoteComposer: Bool = false
    var quickNoteTitle: String = ""
    var quickNoteBody: String = ""

    // Selection, full gallery inspector, queue & undo
    var selectedItemID: UUID? = nil
    var selectedIDs: Set<UUID> = []
    var isSelectionMode: Bool = false
    var inspectorOpen: Bool = false
    var transformSurface: Surface? = nil
    var recentlyCopiedID: UUID? = nil
    var newlyCapturedID: UUID? = nil

    // Sequential Paste Stack (Queue)
    var pasteQueue: [UUID] = []

    // Undo recovery banner
    var latestUndo: UndoSnapshot? = nil
    private var undoDismissTask: Task<Void, Never>?

    // Live animated processing status
    var activityState: ActivityBannerState = .idle
    private var activityResetTask: Task<Void, Never>?
    private var copyPulseTask: Task<Void, Never>?

    // Inline editing & preferences drafts
    var smartActionFilterText: String = ""
    var selectedSmartAction: SmartActionID = .cleanPDFBreaks
    var settingsTab: SettingsTab = .general

    // Plan
    private(set) var plan: PlanStatus = .unrestricted
    private var licenseRecord: LicenseRecord
    var licenseKeyDraft: String = ""
    var licenseMessage: String? = nil
    /// The Pro feature someone just reached for, so the plan screen can point at it.
    var requestedFeature: ProFeature? = nil

    var launchAtLoginUI: Bool = false
    var isEditingSelectedClip: Bool = false
    var editTitleDraft: String = ""
    var editBodyDraft: String = ""
    var newTagDraft: String = ""

    let pasteboard: NSPasteboard
    private var lastChangeCount: Int
    private var pollTimer: Timer?
    private var screenshotWatcher: ScreenshotWatcher?
    private var previousActiveApp: NSRunningApplication?
    private var imageCache: [String: NSImage] = [:]
    private var appIconCache: [String: NSImage] = [:]

    // Window callbacks wired by AppDelegate
    var onToggleIsland: (() -> Void)?
    var onExpandIsland: ((Bool) -> Void)?
    var onCollapseIsland: (() -> Void)?
    var onToggleFullGallery: (() -> Void)?
    var onHideFullGallery: (() -> Void)?
    var onOpenPreferences: (() -> Void)?
    var onSettingsChanged: (() -> Void)?
    /// True while new keys are being chosen, so the old ones don't fire.
    var onPauseShortcuts: ((Bool) -> Void)?
    var onOpenQuiz: (() -> Void)?
    @ObservationIgnored var lookSave: Task<Void, Never>?

    private static let concealedTypes: Set<String> = [
        "org.nspasteboard.TransientType",
        "org.nspasteboard.ConcealedType",
        "org.nspasteboard.AutoGeneratedType",
        "com.agilebits.onepassword"
    ]

    init(store: LocalVaultStore = LocalVaultStore(), pasteboard: NSPasteboard = .general) {
        self.store = store
        self.pasteboard = pasteboard
        self.lastChangeCount = pasteboard.changeCount
        self.settings = store.loadSettings()
        self.items = store.loadClips()
        self.snippets = store.loadSnippets()
        self.workspaces = store.loadWorkspaces()
        self.colors = store.loadColors()
        if let saved = store.loadLicenseRecord() {
            self.licenseRecord = saved
        } else {
            self.licenseRecord = LicenseRecord()
            try? store.saveLicenseRecord(licenseRecord)
        }
        self.plan = PlanStatus.evaluate(record: licenseRecord)
        Theme.shared.wear(settings.look)
        if self.items.isEmpty {
            seedWelcomeClips()
        }
    }

    // MARK: - Computed Gallery & Workspace Data

    var activeWorkspace: WorkspaceItem? {
        guard let id = activeWorkspaceID else { return nil }
        return workspaces.first(where: { $0.id == id })
    }

    var filteredMatches: [SearchMatch] {
        SemanticSearchEngine.search(
            query: searchQuery,
            in: items,
            filterKind: selectedFilter,
            pinnedOnly: pinnedOnly,
            dateRange: dateRange,
            tagFilter: activeTagFilter,
            workspaceID: activeWorkspaceID,
            sortOrder: sortOrder
        )
    }

    var filteredSnippets: [SnippetItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return snippets }
        return snippets.filter {
            $0.title.lowercased().contains(q)
                || $0.keyword.lowercased().contains(q)
                || $0.body.lowercased().contains(q)
                || $0.category.lowercased().contains(q)
        }
    }

    func timelineSections(of matches: [SearchMatch]) -> [TimelineSection] {
        guard !matches.isEmpty else { return [] }

        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [TimelineSection(title: "Best Matches", matches: matches)]
        }
        if sortOrder == .mostUsed {
            return [TimelineSection(title: "Most Reused", matches: matches)]
        }

        let now = Date()
        var order: [String] = []
        var grouped: [String: [SearchMatch]] = [:]
        for m in matches {
            let key = m.item.timelineSectionTitle(relativeTo: now)
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(m)
        }
        return order.compactMap { title in
            grouped[title].map { TimelineSection(title: title, matches: $0) }
        }
    }

    var allTags: [String] {
        Set(items.flatMap(\.tags)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var queuedClips: [ClipItem] {
        pasteQueue.compactMap { id in items.first(where: { $0.id == id }) }
    }

    /// A text editor or small form is open, so plain keys belong to it.
    var isComposing: Bool {
        isEditingSelectedClip || showingNewSnippetComposer || showingNewWorkspaceComposer
            || showingQuickNoteComposer || transformSurface != nil
    }

    var isFiltering: Bool {
        !searchQuery.isEmpty || selectedFilter != nil || pinnedOnly || dateRange != .allTime
            || activeTagFilter != nil || activeWorkspaceID != nil
    }

    func resetFilters() {
        searchQuery = ""
        selectedFilter = nil
        pinnedOnly = false
        dateRange = .allTime
        activeTagFilter = nil
        activeWorkspaceID = nil
    }

    /// The clip Return pastes: the selected one, or the first when nothing visible is selected.
    func activeMatch(in matches: [SearchMatch]) -> SearchMatch? {
        matches.first { $0.item.id == selectedItemID } ?? matches.first
    }

    func moveSelection(by delta: Int, in matches: [SearchMatch]) {
        moveSelection(by: delta, from: activeMatch(in: matches), in: matches)
    }

    func moveSelection(by delta: Int, from active: SearchMatch?, in matches: [SearchMatch]) {
        guard let active, let index = matches.firstIndex(where: { $0.item.id == active.item.id }) else { return }
        select(matches[min(max(index + delta, 0), matches.count - 1)].item)
    }

    func select(_ item: ClipItem) {
        guard selectedItemID != item.id else { return }
        selectedItemID = item.id
        isEditingSelectedClip = false
        qrPreviewClipID = nil
    }

    // MARK: - Plan

    #if DEBUG
    func previewPlan(_ plan: PlanStatus) { self.plan = plan }
    #endif

    func refreshPlan() {
        plan = PlanStatus.evaluate(record: licenseRecord)
    }

    /// Returns whether a Pro feature may run. If it may not, opens the plan screen instead.
    func require(_ feature: ProFeature) -> Bool {
        refreshPlan()
        if plan.hasPro { return true }
        showPlan(for: feature)
        return false
    }

    func showPlan(for feature: ProFeature? = nil) {
        requestedFeature = feature
        settingsTab = .plan
        onOpenPreferences?()
    }

    func activateLicense() {
        guard let publicKey = LicenseConfig.publicKeyBase64 else { return }
        do {
            let license = try LicenseCodec.verify(licenseKeyDraft, publicKeyBase64: publicKey)
            licenseRecord.licenseKey = licenseKeyDraft
            try store.saveLicenseRecord(licenseRecord)
            refreshPlan()
            licenseKeyDraft = ""
            licenseMessage = nil
            requestedFeature = nil
            toastHUD.show(message: "Thank you, \(license.licensee). Pro is on.", symbol: "checkmark.seal.fill")
        } catch LicenseError.badSignature {
            licenseMessage = "This key wasn’t issued for Pastability. Check that you copied all of it."
        } catch is LicenseError {
            licenseMessage = "That doesn’t look like a license key. It should start with PSTB1."
        } catch {
            licenseMessage = "The key is valid but couldn’t be saved: \(error.localizedDescription)"
        }
    }

    func removeLicense() {
        licenseRecord.licenseKey = nil
        try? store.saveLicenseRecord(licenseRecord)
        refreshPlan()
    }

    func workspace(for id: UUID?) -> WorkspaceItem? {
        guard let id else { return nil }
        return workspaces.first(where: { $0.id == id })
    }

    func cachedImage(for fileName: String) -> NSImage? {
        if let cached = imageCache[fileName] { return cached }
        let url = store.imageURL(for: fileName)
        guard let loaded = NSImage(contentsOf: url) else { return nil }
        if imageCache.count > 140 { imageCache.removeAll() }
        imageCache[fileName] = loaded
        return loaded
    }

    func appIcon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = appIconCache[bundleID] { return cached }
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        appIconCache[bundleID] = icon
        return icon
    }

    func formattedFileSize(at path: String) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let bytes = attrs[.size] as? Int64
        else { return nil }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    func isClipSensitive(_ item: ClipItem) -> Bool {
        guard settings.blurSensitiveClips, !item.textContent.isEmpty else { return false }
        return SensitiveDataDetector.containsSensitiveSecret(item.textContent)
    }

    /// True while a detected secret should stay masked on screen.
    func isConcealed(_ item: ClipItem) -> Bool {
        !revealedSecretIDs.contains(item.id) && isClipSensitive(item)
    }

    func toggleReveal(_ item: ClipItem) {
        if revealedSecretIDs.remove(item.id) == nil { revealedSecretIDs.insert(item.id) }
    }

    // MARK: - Workspaces & Scratchpad Quick Notes

    func createWorkspace(name: String, accentHex: String, sticker: String? = nil) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, require(.workspaces) else { return }
        let ws = WorkspaceItem(name: trimmed, accentHex: accentHex, symbolName: "folder.fill", sticker: sticker)
        workspaces.append(ws)
        activeWorkspaceID = ws.id
        persistWorkspaces()
        setCompleted("Added \(trimmed)", symbol: "folder.badge.plus")
    }

    func changeWorkspace(_ id: UUID, _ change: (inout WorkspaceItem) -> Void) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        change(&workspaces[index])
        persistWorkspaces()
    }

    /// Puts the galleries from the quiz in place. Galleries with clips in them always stay.
    func useGalleries(for profile: Profile) {
        workspaces = profile.galleries(replacing: workspaces, inUse: Set(items.compactMap(\.workspaceID)))
        persistWorkspaces()
    }

    func replaceWorkspaces(_ list: [WorkspaceItem]) {
        workspaces = list
        persistWorkspaces()
    }

    func deleteWorkspace(_ ws: WorkspaceItem) {
        if activeWorkspaceID == ws.id { activeWorkspaceID = nil }
        for idx in items.indices where items[idx].workspaceID == ws.id {
            items[idx].workspaceID = nil
        }
        workspaces.removeAll { $0.id == ws.id }
        persistWorkspaces()
        persist()
    }

    func assignWorkspace(_ workspaceID: UUID?, to clipIDs: [UUID]) {
        let targetSet = Set(clipIDs)
        for idx in items.indices where targetSet.contains(items[idx].id) {
            items[idx].workspaceID = workspaceID
        }
        persist()
        let wsName = workspace(for: workspaceID)?.name ?? "All"
        setCompleted("Moved to \(wsName)", symbol: "tray.and.arrow.down.fill")
    }

    func createQuickNote(title: String, body: String) {
        let b = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !b.isEmpty else { return }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = t.isEmpty ? String(b.split(whereSeparator: \.isNewline).first ?? "Quick Note") : t
        let clip = ClipItem(
            kind: .text,
            title: String(resolvedTitle.prefix(64)),
            textContent: b,
            sourceAppName: "Scratchpad",
            isPinned: false,
            tags: ["Note"],
            workspaceID: activeWorkspaceID
        )
        insertOrBump(clip)
        setCompleted("Saved quick note", symbol: "note.text.badge.plus")
    }

    // MARK: - File Vault: Drop Ingest, Pick Files & Zip Archive

    func openFilePickerAndStage() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = "Add"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            ingestDroppedURLs(panel.urls)
        }
    }

    func ingestDroppedURLs(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "webp", "heic", "tiff", "gif"]
        let targetWorkspace = activeWorkspaceID ?? workspaces.first(where: { $0.name == "Drops" })?.id

        if urls.count == 1, let single = urls.first, imageExts.contains(single.pathExtension.lowercased()),
           let data = try? Data(contentsOf: single),
           let image = NSImage(data: data),
           let pngData = pngRepresentation(of: image) {
            let clipID = UUID()
            let hash = ClipClassifier.sha256Hex(pngData)
            let savedName = items.contains { $0.contentHash == hash } ? nil : try? store.saveImageData(pngData, id: clipID)
            let rep = image.representations.first
            let clip = ClipItem(
                id: clipID,
                kind: .image,
                title: single.deletingPathExtension().lastPathComponent,
                imageFileName: savedName,
                imageWidth: rep?.pixelsWide ?? Int(image.size.width),
                imageHeight: rep?.pixelsHigh ?? Int(image.size.height),
                filePaths: [single.path],
                sourceAppName: "Dropped file",
                workspaceID: targetWorkspace,
                contentHash: hash
            )
            insertOrBump(clip)
            setProcessing("Reading text in image…", symbol: "text.viewfinder")
            Task {
                if let ocr = await ocrService.recognizeText(in: pngData) {
                    applyOCRResult(ocr, to: clipID, renameIfGeneric: false)
                }
                setCompleted("Added \(single.lastPathComponent)", symbol: "photo.badge.plus")
            }
            return
        }

        let paths = urls.map(\.path)
        let title = paths.count == 1
            ? urls[0].lastPathComponent
            : "\(paths.count) Files — \(urls[0].lastPathComponent)"
        let clip = ClipItem(
            kind: .file,
            title: title,
            textContent: paths.joined(separator: "\n"),
            filePaths: paths,
            sourceAppName: "Dropped file",
            workspaceID: targetWorkspace
        )
        insertOrBump(clip)
        setCompleted("Added \(title)", symbol: "folder.badge.plus")
    }

    /// An image dragged in from a web page or another app, with no file behind it.
    func ingestDroppedImage(_ image: NSImage) {
        guard let pngData = pngRepresentation(of: image) else { return }
        let id = UUID()
        let hash = ClipClassifier.sha256Hex(pngData)
        let isNew = !items.contains { $0.contentHash == hash }
        let rep = image.representations.first
        insertOrBump(ClipItem(
            id: id,
            kind: .image,
            title: "Dropped image",
            imageFileName: isNew ? try? store.saveImageData(pngData, id: id) : nil,
            imageWidth: rep?.pixelsWide ?? Int(image.size.width),
            imageHeight: rep?.pixelsHigh ?? Int(image.size.height),
            sourceAppName: "Dropped",
            workspaceID: activeWorkspaceID,
            contentHash: hash
        ))
        setCompleted("Image kept", symbol: "photo.badge.plus")
        Task {
            if let text = await ocrService.recognizeText(in: pngData) { applyOCRResult(text, to: id, renameIfGeneric: true) }
        }
    }

    /// Compresses files into one archive on the Desktop and keeps the archive as a clip.
    func compressToZip(_ urls: [URL]) {
        let sources = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard let first = sources.first else {
            toastHUD.show(message: "The original file has moved or been deleted", symbol: "exclamationmark.triangle")
            return
        }
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? first.deletingLastPathComponent()
        let name = sources.count == 1 ? first.deletingPathExtension().lastPathComponent : "\(sources.count) files"
        let archive = Self.unusedURL(in: desktop, name: name, extension: "zip")
        setProcessing("Making a ZIP…", symbol: "doc.zipper")

        Task {
            if await Self.zip(sources, into: archive) {
                ingestDroppedURLs([archive])
                setCompleted("ZIP saved", symbol: "doc.zipper")
                toastHUD.show(message: "\(archive.lastPathComponent) is on your Desktop", symbol: "doc.zipper")
            } else {
                activityState = .idle
                toastHUD.show(message: "Couldn’t make the ZIP", symbol: "exclamationmark.triangle")
            }
        }
    }

    /// A name that nothing in the folder uses yet: "Report.zip", then "Report 2.zip".
    nonisolated static func unusedURL(in folder: URL, name: String, extension ext: String) -> URL {
        let suffix = ext.isEmpty ? "" : ".\(ext)"
        var candidate = folder.appendingPathComponent(name + suffix)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(name) \(number)\(suffix)")
            number += 1
        }
        return candidate
    }

    /// Adds each file by name from its own folder, so the archive holds no full paths.
    @concurrent
    nonisolated static func zip(_ originals: [URL], into archive: URL) async -> Bool {
        var sources = originals
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("pastability-zip-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: staging) }
        if Set(originals.map { $0.lastPathComponent.lowercased() }).count < originals.count {
            // Two files share a name. Number the copies, or the second would replace the first in the archive.
            do {
                try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
                sources = try originals.map { original in
                    let copy = unusedURL(in: staging, name: original.deletingPathExtension().lastPathComponent, extension: original.pathExtension)
                    try FileManager.default.copyItem(at: original, to: copy)
                    return copy
                }
            } catch { return false }
        }
        for source in sources {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            process.currentDirectoryURL = source.deletingLastPathComponent()
            process.arguments = ["-r", "-q", "-y", archive.path, "./" + source.lastPathComponent, "-x", "*.DS_Store"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { return false }
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return false }
        }
        return true
    }

    // MARK: - Live Animated Process Status

    func setProcessing(_ label: String, symbol: String = "arrow.trianglehead.2.clockwise") {
        activityResetTask?.cancel()
        activityState = .processing(label: label, symbol: symbol)
    }

    func setCompleted(_ label: String, symbol: String = "checkmark.circle.fill") {
        activityResetTask?.cancel()
        activityState = .completed(label: label, symbol: symbol)
        activityResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(2000))
            guard !Task.isCancelled else { return }
            self.activityState = .idle
        }
    }

    private func playSubtleFeedbackSound() {
        guard settings.playSubtleSounds else { return }
        NSSound(named: NSSound.Name("Tink"))?.play()
    }

    // MARK: - Monitoring

    func startMonitoring() {
        lastChangeCount = pasteboard.changeCount
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkPasteboard()
            }
        }
        // Defer optional folder watchers & Documents backups so launch is instantaneous and never blocks UI
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))
            self.configureScreenshotWatcher()
            self.runDailyBackupIfNeeded()
        }
    }

    func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
        screenshotWatcher?.stop()
    }

    func rememberFrontmostAppIfExternal() {
        guard let front = NSWorkspace.shared.frontmostApplication, front != .current else { return }
        previousActiveApp = front
    }

    /// Gives the keyboard back to the app that had it before the shelf opened.
    func returnFocus() {
        guard NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }),
              let previousActiveApp, !previousActiveApp.isTerminated else { return }
        previousActiveApp.activate()
    }

    func configureScreenshotWatcher() {
        if screenshotWatcher == nil {
            screenshotWatcher = ScreenshotWatcher { [weak self] url in
                self?.ingestScreenshotFile(at: url)
            }
        }
        screenshotWatcher?.configure(
            watchDesktop: settings.watchDesktopScreenshots,
            watchDownloads: settings.watchDownloadsScreenshots
        )
    }

    func updateSettings(_ mutate: (inout PastabilitySettings) -> Void) {
        mutate(&settings)
        settings.look = settings.look.tidied
        Theme.shared.wear(settings.look)
        do {
            try store.saveSettings(settings)
        } catch {
            Self.logger.error("Failed saving settings: \(error.localizedDescription, privacy: .public)")
        }
        configureScreenshotWatcher()
        applyDockVisibility()
        onSettingsChanged?()
    }

    func applyDockVisibility() {
        let policy: NSApplication.ActivationPolicy = settings.showDockIcon ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
    }

    // MARK: - Clipboard Polling

    func checkPasteboard() {
        let pb = pasteboard
        guard pb.changeCount != lastChangeCount else { return }
        // Noted even while paused, so resuming never saves something copied during the pause.
        lastChangeCount = pb.changeCount
        clipboardItemID = nil
        guard !isPaused else { return }

        let typeNames = Set((pb.types ?? []).map(\.rawValue))
        if !Self.concealedTypes.isDisjoint(with: typeNames) {
            return
        }

        let frontApp = NSWorkspace.shared.frontmostApplication
        let bundleID = frontApp?.bundleIdentifier
        if let bundleID, settings.excludedBundleIDs.contains(bundleID) {
            return
        }
        let appName = frontApp?.localizedName

        // 1. Finder files
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            let paths = urls.map(\.path)
            let title = paths.count == 1
                ? URL(fileURLWithPath: paths[0]).lastPathComponent
                : "\(paths.count) Files — \(URL(fileURLWithPath: paths[0]).lastPathComponent)"
            let clip = ClipItem(
                kind: .file,
                title: title,
                textContent: paths.joined(separator: "\n"),
                filePaths: paths,
                sourceAppName: appName,
                sourceBundleID: bundleID,
                workspaceID: activeWorkspaceID
            )
            insertOrBump(clip)
            clipboardItemID = newlyCapturedID
            setCompleted("Captured \(title)", symbol: "folder.badge.plus")
            return
        }

        // 2. Images
        if let image = NSImage(pasteboard: pb),
           let pngData = pngRepresentation(of: image),
           !pngData.isEmpty {
            let hash = ClipClassifier.sha256Hex(pngData)
            if let existingIdx = items.firstIndex(where: { $0.contentHash == hash }) {
                let id = items[existingIdx].id
                items[existingIdx].createdAt = Date()
                items[existingIdx].lastUsedAt = Date()
                sortAndPersist()
                newlyCapturedID = id
                clipboardItemID = id
                setCompleted("Refreshed image", symbol: "photo")
                return
            }

            let clipID = UUID()
            let savedName = try? store.saveImageData(pngData, id: clipID)
            let rep = image.representations.first
            let w = rep?.pixelsWide ?? Int(image.size.width)
            let h = rep?.pixelsHigh ?? Int(image.size.height)

            let clip = ClipItem(
                id: clipID,
                kind: .image,
                title: "Image (\(w)×\(h))",
                imageFileName: savedName,
                imageWidth: w,
                imageHeight: h,
                sourceAppName: appName,
                sourceBundleID: bundleID,
                workspaceID: activeWorkspaceID,
                contentHash: hash
            )
            insertOrBump(clip)
            clipboardItemID = newlyCapturedID
            setProcessing("Reading text in image…", symbol: "text.viewfinder")

            Task {
                if let ocr = await ocrService.recognizeText(in: pngData) {
                    applyOCRResult(ocr, to: clipID, renameIfGeneric: true)
                    setCompleted("Text in image is searchable", symbol: "text.viewfinder")
                } else {
                    setCompleted("Saved image", symbol: "photo")
                }
            }
            return
        }

        // 3. Text / Link / Code / Color
        if let string = pb.string(forType: .string),
           !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var clip = ClipClassifier.classifyText(
                string,
                sourceAppName: appName,
                sourceBundleID: bundleID
            )
            clip.workspaceID = activeWorkspaceID
            insertOrBump(clip)
            clipboardItemID = newlyCapturedID
            setCompleted("\(clip.kind.singularName) saved", symbol: clip.kind.symbolName)
        }
    }

    private func ingestScreenshotFile(at url: URL) {
        guard let data = try? Data(contentsOf: url),
              let image = NSImage(data: data),
              let pngData = pngRepresentation(of: image)
        else { return }

        let hash = ClipClassifier.sha256Hex(pngData)
        guard !items.contains(where: { $0.contentHash == hash }) else { return }

        let clipID = UUID()
        let savedName = try? store.saveImageData(pngData, id: clipID)
        let rep = image.representations.first
        let w = rep?.pixelsWide ?? Int(image.size.width)
        let h = rep?.pixelsHigh ?? Int(image.size.height)

        let clip = ClipItem(
            id: clipID,
            kind: .screenshot,
            title: url.deletingPathExtension().lastPathComponent,
            imageFileName: savedName,
            imageWidth: w,
            imageHeight: h,
            filePaths: [url.path],
            sourceAppName: "Screenshot",
            workspaceID: activeWorkspaceID,
            contentHash: hash
        )
        insertOrBump(clip)
        setProcessing("Reading screenshot…", symbol: "camera.viewfinder")

        Task {
            if let ocr = await ocrService.recognizeText(in: pngData) {
                applyOCRResult(ocr, to: clipID, renameIfGeneric: true)
                setCompleted("Screenshot is searchable", symbol: "camera.viewfinder")
            } else {
                setCompleted("Screenshot saved", symbol: "camera.viewfinder")
            }
        }
    }

    private func applyOCRResult(_ ocrText: String, to clipID: UUID, renameIfGeneric: Bool) {
        guard let idx = items.firstIndex(where: { $0.id == clipID }) else { return }
        items[idx].ocrText = ocrText
        if renameIfGeneric {
            let smart = ClipClassifier.smartTitleFromOCR(ocrText, fallbackFileName: items[idx].filePaths.first)
            if !smart.isEmpty {
                items[idx].title = smart
            }
        }
        persist()
    }

    // MARK: - Interactive Screen OCR (⌃⌘T)

    func triggerInteractiveScreenOCR() {
        guard !isCapturingOCR else { return }
        isCapturingOCR = true
        setProcessing("Select region…", symbol: "text.viewfinder")
        onHideFullGallery?()
        if !islandPinnedOpen { onCollapseIsland?() }

        Task {
            defer { isCapturingOCR = false }
            guard let captured = await ocrService.captureScreenRegionAndExtractText() else {
                activityState = .idle
                return
            }

            let extracted = captured.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !extracted.isEmpty {
                writeStringToPasteboard(extracted)
                let clip = ClipItem(
                    kind: .text,
                    title: ClipClassifier.smartTitleFromOCR(extracted),
                    textContent: extracted,
                    ocrText: extracted,
                    sourceAppName: "Vision OCR",
                    tags: ["OCR"],
                    workspaceID: activeWorkspaceID
                )
                insertOrBump(clip)
                playSubtleFeedbackSound()
                setCompleted("Text copied", symbol: "text.viewfinder")
                toastHUD.show(message: "Text from the screen copied", symbol: "text.viewfinder")
            } else {
                let clipID = UUID()
                let savedName = try? store.saveImageData(captured.imageData, id: clipID)
                let img = NSImage(data: captured.imageData)
                let clip = ClipItem(
                    id: clipID,
                    kind: .screenshot,
                    title: "Captured Region",
                    imageFileName: savedName,
                    imageWidth: img.map { Int($0.size.width) },
                    imageHeight: img.map { Int($0.size.height) },
                    sourceAppName: "Vision OCR",
                    workspaceID: activeWorkspaceID,
                    contentHash: ClipClassifier.sha256Hex(captured.imageData)
                )
                insertOrBump(clip)
                setCompleted("Region saved", symbol: "photo")
                toastHUD.show(message: "No text found, so the image was saved", symbol: "photo")
            }
        }
    }

    // MARK: - Copy Back, Paste, Snippets, Merge & Sequential Queue

    func copyBackItem(_ item: ClipItem, plainTextOnly: Bool = false) {
        bumpUsageStats(for: item.id)
        writeClipToPasteboard(item, plainTextOnly: plainTextOnly)
        triggerCopyPulse(for: item.id)
        playSubtleFeedbackSound()
        setCompleted(plainTextOnly ? "Copied as plain text" : "Copied", symbol: "checkmark.circle.fill")
    }

    func pasteItem(_ item: ClipItem, plainTextOnly: Bool = false) {
        bumpUsageStats(for: item.id)
        writeClipToPasteboard(item, plainTextOnly: plainTextOnly)
        triggerCopyPulse(for: item.id)
        playSubtleFeedbackSound()
        setCompleted("Pasted", symbol: "doc.on.clipboard.fill")
        onHideFullGallery?()
        if !islandPinnedOpen { onCollapseIsland?() }
        performAutoPasteIfPossible(toastFallback: plainTextOnly ? "Copied as plain text. Press ⌘V to paste." : "Copied. Press ⌘V to paste.")
    }

    func pasteTransformedText(_ transformed: String, saveAsNewClip: Bool = false) {
        writeStringToPasteboard(transformed)
        if saveAsNewClip {
            var clip = ClipClassifier.classifyText(transformed, sourceAppName: "Smart Paste")
            clip.workspaceID = activeWorkspaceID
            insertOrBump(clip)
        }
        playSubtleFeedbackSound()
        setCompleted("Transformed", symbol: "wand.and.stars")
        onHideFullGallery?()
        if !islandPinnedOpen { onCollapseIsland?() }
        performAutoPasteIfPossible(toastFallback: "Copied. Press ⌘V to paste.")
    }

    func copyOnlyString(_ text: String, label: String = "Copied") {
        writeStringToPasteboard(text)
        playSubtleFeedbackSound()
        setCompleted(label, symbol: "doc.on.doc.fill")
        toastHUD.show(message: label, symbol: "doc.on.doc")
    }

    /// Copies one way of writing a color, and keeps it in the history like anything else you copy.
    func copyColor(_ code: String, of color: ParsedColor, from source: String? = nil) {
        writeStringToPasteboard(code)
        insertOrBump(ClipItem(kind: .color, title: color.hexString, textContent: code, sourceAppName: source ?? "Color wall", parsedColor: color))
        clipboardItemID = newlyCapturedID
        playSubtleFeedbackSound()
        setCompleted(code.count > 34 ? "\(color.hexString) copied for AI" : "\(code) copied", symbol: "paintpalette.fill")
        wall.noteCopy(code)
    }

    /// Return in the Colors gallery: the code of the picked color goes where you were typing.
    func pastePickedColor() {
        guard let picked = pickedColor else { return }
        copyColor(picked.color)
        onHideFullGallery?()
        if !islandPinnedOpen { onCollapseIsland?() }
        performAutoPasteIfPossible(toastFallback: "\(picked.color.hexString) copied. Press ⌘V to paste.")
    }

    /// The app you were in before Pastability came to the front.
    var externalAppName: String? { previousActiveApp?.localizedName }

    func useSnippet(_ snippet: SnippetItem, copyOnly: Bool = false) {
        let currentPB = pasteboard.string(forType: .string) ?? ""
        let expanded = snippet.expanded(clipboard: currentPB)
        if let idx = snippets.firstIndex(where: { $0.id == snippet.id }) {
            snippets[idx].useCount += 1
            persistSnippets()
        }
        writeStringToPasteboard(expanded)
        playSubtleFeedbackSound()
        setCompleted("Snippet copied", symbol: "text.badge.star")
        if copyOnly {
            toastHUD.show(message: "Snippet copied", symbol: "text.badge.star")
        } else {
            onHideFullGallery?()
            if !islandPinnedOpen { onCollapseIsland?() }
            performAutoPasteIfPossible(toastFallback: "Snippet copied. Press ⌘V to paste.")
        }
    }

    func createSnippet(title: String, keyword: String, body: String, category: String = "Custom") {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !b.isEmpty else { return }
        if snippets.count >= LicenseConfig.freeSnippetLimit, !require(.snippets) { return }
        let s = SnippetItem(
            title: t,
            keyword: keyword.trimmingCharacters(in: .whitespacesAndNewlines),
            body: b,
            category: category
        )
        snippets.insert(s, at: 0)
        persistSnippets()
        setCompleted("Saved snippet", symbol: "text.badge.plus")
    }

    func saveClipAsSnippet(_ item: ClipItem) {
        let body = item.textContent.isEmpty ? (item.ocrText ?? item.title) : item.textContent
        guard !body.isEmpty else { return }
        createSnippet(title: String(item.title.prefix(36)), keyword: "", body: body, category: item.kind.displayName)
    }

    func deleteSnippet(_ snippet: SnippetItem) {
        snippets.removeAll { $0.id == snippet.id }
        persistSnippets()
        offerUndo(UndoSnapshot(label: "Snippet deleted", restoredSnippet: snippet))
    }

    func copyMergedSelection(separator: String = "\n\n", saveMergedClip: Bool = false) {
        let ordered = filteredMatches.map(\.item).filter { selectedIDs.contains($0.id) }
        guard !ordered.isEmpty else { return }
        if ordered.count == 1, let single = ordered.first {
            copyBackItem(single)
            return
        }
        let merged = ordered.map { item -> String in
            if !item.textContent.isEmpty { return item.textContent }
            if let ocr = item.ocrText, !ocr.isEmpty { return ocr }
            return item.title
        }.joined(separator: separator)

        writeStringToPasteboard(merged)
        for item in ordered { bumpUsageStats(for: item.id) }
        if saveMergedClip {
            let clip = ClipItem(
                kind: .text,
                title: "Merged \(ordered.count) Clips",
                textContent: merged,
                sourceAppName: "Pastability Merge",
                tags: ["Merged"],
                workspaceID: activeWorkspaceID
            )
            insertOrBump(clip)
        }
        playSubtleFeedbackSound()
        setCompleted("Merged \(ordered.count) clips", symbol: "square.stack.3d.up.fill")
        toastHUD.show(message: "Merged & copied \(ordered.count) clips", symbol: "checkmark.circle.fill")
    }

    func enqueueItem(_ id: UUID) {
        guard require(.pasteQueue) else { return }
        if !pasteQueue.contains(id) {
            pasteQueue.append(id)
            setCompleted("Queued (\(pasteQueue.count))", symbol: "list.number")
        }
    }

    func enqueueSelected() {
        guard require(.pasteQueue) else { return }
        let ordered = filteredMatches.map(\.item.id).filter { selectedIDs.contains($0) }
        for id in ordered where !pasteQueue.contains(id) {
            pasteQueue.append(id)
        }
        setCompleted("Queued \(ordered.count) clips", symbol: "list.number")
    }

    func removeFromQueue(_ id: UUID) {
        pasteQueue.removeAll { $0 == id }
    }

    func clearQueue() {
        pasteQueue.removeAll()
    }

    func pasteNextFromQueue() {
        while let nextID = pasteQueue.first {
            pasteQueue.removeFirst()
            if let item = items.first(where: { $0.id == nextID }) {
                pasteItem(item)
                let rem = pasteQueue.count
                toastHUD.show(
                    message: rem > 0 ? "Pasted. \(rem) left in the queue." : "Pasted. That was the last one in the queue.",
                    symbol: rem > 0 ? "list.number" : "checkmark.seal.fill"
                )
                return
            }
        }
        toastHUD.show(message: "The paste queue is empty", symbol: "tray")
    }

    private func triggerCopyPulse(for id: UUID) {
        copyPulseTask?.cancel()
        recentlyCopiedID = id
        copyPulseTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            if self.recentlyCopiedID == id {
                self.recentlyCopiedID = nil
            }
        }
    }

    private func bumpUsageStats(for id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].lastUsedAt = Date()
        items[idx].pasteCount += 1
        persist()
    }

    private func writeClipToPasteboard(_ item: ClipItem, plainTextOnly: Bool) {
        switch item.kind {
        case .image, .screenshot:
            if plainTextOnly, let ocr = item.ocrText, !ocr.isEmpty {
                writeStringToPasteboard(ocr)
            } else if let fileName = item.imageFileName,
                      let img = cachedImage(for: fileName) {
                writeImageToPasteboard(img)
            } else if !item.textContent.isEmpty {
                writeStringToPasteboard(item.textContent)
            }
        case .file:
            if plainTextOnly {
                writeStringToPasteboard(item.filePaths.joined(separator: "\n"))
            } else {
                let urls = item.filePaths.map { URL(fileURLWithPath: $0) as NSURL }
                let pb = pasteboard
                pb.clearContents()
                pb.writeObjects(urls)
                lastChangeCount = pb.changeCount
            }
        default:
            let text = plainTextOnly ? SmartPasteEngine.cleanPlainText(item.textContent) : item.textContent
            writeStringToPasteboard(text)
        }
        clipboardItemID = item.id
    }

    private func writeStringToPasteboard(_ text: String) {
        clipboardItemID = nil
        let pb = pasteboard
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastChangeCount = pb.changeCount
    }

    private func writeImageToPasteboard(_ image: NSImage) {
        let pb = pasteboard
        pb.clearContents()
        pb.writeObjects([image])
        lastChangeCount = pb.changeCount
    }

    private func performAutoPasteIfPossible(toastFallback: String) {
        guard settings.autoPasteOnSelect, AXIsProcessTrusted() else {
            toastHUD.show(message: toastFallback, symbol: "doc.on.clipboard")
            return
        }
        if let prev = previousActiveApp, !prev.isTerminated {
            prev.activate()
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            sendCommandVKeystroke()
        }
    }

    private func sendCommandVKeystroke() {
        let source = CGEventSource(stateID: .hidSystemState)
        let vKeyCode: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    // MARK: - Selection, Editing, Tags, Delete & Undo

    func toggleSelection(for id: UUID) {
        if selectedIDs.contains(id) { selectedIDs.remove(id) }
        else { selectedIDs.insert(id) }
        if !selectedIDs.isEmpty { isSelectionMode = true }
    }

    func selectAllVisible() {
        selectedIDs = Set(filteredMatches.map(\.item.id))
        isSelectionMode = !selectedIDs.isEmpty
    }

    func clearSelection() {
        selectedIDs.removeAll()
        isSelectionMode = false
    }

    func beginEditing(_ item: ClipItem) {
        selectedItemID = item.id
        editTitleDraft = item.title
        editBodyDraft = item.textContent
        isEditingSelectedClip = true
    }

    func saveEdits(for id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let trimmedTitle = editTitleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty { items[idx].title = trimmedTitle }
        items[idx].textContent = editBodyDraft
        isEditingSelectedClip = false
        persist()
        setCompleted("Saved edits", symbol: "checkmark.circle.fill")
    }

    func addTag(_ rawTag: String, to ids: [UUID]) {
        let tag = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return }
        for id in ids {
            if let idx = items.firstIndex(where: { $0.id == id }),
               !items[idx].tags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                items[idx].tags.append(tag)
            }
        }
        persist()
        setCompleted("Tagged #\(tag)", symbol: "tag.fill")
    }

    func removeTag(_ tag: String, from id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].tags.removeAll { $0 == tag }
        persist()
    }

    func insertOrBump(_ newItem: ClipItem) {
        if let existingIndex = items.firstIndex(where: { $0.contentHash == newItem.contentHash }) {
            // Copied again, so it counts as new and moves back to the front.
            items[existingIndex].createdAt = Date()
            items[existingIndex].lastUsedAt = Date()
            if items[existingIndex].sourceAppName == nil {
                items[existingIndex].sourceAppName = newItem.sourceAppName
            }
            if items[existingIndex].workspaceID == nil, let ws = newItem.workspaceID {
                items[existingIndex].workspaceID = ws
            }
            newlyCapturedID = items[existingIndex].id
        } else {
            items.insert(newItem, at: 0)
            newlyCapturedID = newItem.id
            trimHistoryIfNeeded()
        }
        sortAndPersist()
    }

    func togglePin(_ item: ClipItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].isPinned.toggle()
        sortAndPersist()
    }

    func pinSelected(_ pinned: Bool) {
        for idx in items.indices where selectedIDs.contains(items[idx].id) {
            items[idx].isPinned = pinned
        }
        sortAndPersist()
        setCompleted(pinned ? "Pinned \(selectedIDs.count)" : "Unpinned \(selectedIDs.count)", symbol: "pin.fill")
    }

    func deleteItem(_ item: ClipItem) {
        let visible = filteredMatches.map(\.item.id)
        recordUndo(label: "Clip deleted", removed: [item])
        items.removeAll { $0.id == item.id }
        selectedIDs.remove(item.id)
        pasteQueue.removeAll { $0 == item.id }
        if qrPreviewClipID == item.id { qrPreviewClipID = nil }
        if selectedItemID == item.id, let index = visible.firstIndex(of: item.id) {
            selectedItemID = index + 1 < visible.count ? visible[index + 1] : visible.dropLast().last
        }
        persist()
    }

    func deleteSelected() {
        let removed = items.filter { selectedIDs.contains($0.id) }
        guard !removed.isEmpty else { return }
        recordUndo(label: "Deleted \(removed.count) clips", removed: removed)
        items.removeAll { selectedIDs.contains($0.id) }
        pasteQueue.removeAll { selectedIDs.contains($0) }
        clearSelection()
        persist()
    }

    func clearUnpinnedHistory(olderThanDays: Int? = nil) {
        let cutoff: Date? = olderThanDays.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }
        let removed = items.filter { item in
            guard !item.isPinned else { return false }
            if let ws = activeWorkspaceID, item.workspaceID != ws { return false }
            if let cutoff { return item.createdAt < cutoff }
            return true
        }
        guard !removed.isEmpty else {
            toastHUD.show(message: "Nothing to clear", symbol: "sparkles")
            return
        }
        let label = olderThanDays.map { "Cleared \(removed.count) clips older than \($0) days" } ?? "Cleared \(removed.count) clips"
        recordUndo(label: label, removed: removed)
        let removedIDs = Set(removed.map(\.id))
        items.removeAll { removedIDs.contains($0.id) }
        pasteQueue.removeAll { removedIDs.contains($0) }
        selectedIDs.subtract(removedIDs)
        persist()
    }

    private func recordUndo(label: String, removed: [ClipItem]) {
        offerUndo(UndoSnapshot(label: label, restoredItems: removed))
    }

    func offerUndo(_ snapshot: UndoSnapshot) {
        undoDismissTask?.cancel()
        // The offer being replaced can no longer be undone, so its images can go.
        latestUndo?.restoredItems.forEach { store.deleteImage(named: $0.imageFileName) }
        latestUndo = snapshot
        undoDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            if let expired = self.latestUndo {
                for clip in expired.restoredItems {
                    self.store.deleteImage(named: clip.imageFileName)
                }
                self.latestUndo = nil
            }
        }
    }

    func undoLastDelete() {
        undoDismissTask?.cancel()
        guard let snap = latestUndo else { return }
        latestUndo = nil
        if let snippet = snap.restoredSnippet {
            snippets.insert(snippet, at: 0)
            persistSnippets()
            setCompleted("Snippet restored", symbol: "arrow.uturn.backward.circle.fill")
            return
        }
        if let deleted = snap.restoredPin {
            colors.restore(deleted.pin, at: deleted.index)
            persistColors()
            wall.selectedPin = deleted.pin.id
            setCompleted("\(deleted.pin.serial) restored", symbol: "arrow.uturn.backward.circle.fill")
            return
        }
        let existingIDs = Set(items.map(\.id))
        let toRestore = snap.restoredItems.filter { !existingIDs.contains($0.id) }
        items.append(contentsOf: toRestore)
        sortAndPersist()
        setCompleted("Restored \(toRestore.count) clips", symbol: "arrow.uturn.backward.circle.fill")
    }

    // MARK: - Backups & Permissions

    func runBackupNow() {
        setProcessing("Writing backup…", symbol: "externaldrive.badge.plus")
        do {
            let url = try store.writeBackup(items: items, colors: colors)
            updateSettings { $0.lastBackupDate = Date() }
            setCompleted("Backed up", symbol: "externaldrive.badge.checkmark")
            toastHUD.show(message: "Backup saved: \(url.lastPathComponent)", symbol: "externaldrive.badge.checkmark")
        } catch {
            Self.logger.error("Backup failed: \(error.localizedDescription, privacy: .public)")
            activityState = .idle
            toastHUD.show(message: "Backup failed. Check that Pastability can access Documents.", symbol: "exclamationmark.triangle")
        }
    }

    func runDailyBackupIfNeeded() {
        guard settings.autoBackupToDocuments else { return }
        if let last = settings.lastBackupDate,
           Date().timeIntervalSince(last) < 86_400 {
            return
        }
        let snapshot = items, pins = colors
        let storeRef = store
        Task {
            let ok = await writeBackupInBackground(store: storeRef, items: snapshot, colors: pins)
            if ok {
                self.settings.lastBackupDate = Date()
                try? self.store.saveSettings(self.settings)
            }
        }
    }

    @concurrent
    private nonisolated func writeBackupInBackground(store: LocalVaultStore, items: [ClipItem], colors: ColorCollection) async -> Bool {
        (try? store.writeBackup(items: items, colors: colors)) != nil
    }

    func restoreFromBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = store.backupDirectory
        panel.message = "Choose a Pastability backup. Clips and colors you already have are left alone."
        panel.prompt = "Restore"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let backup = try store.readBackup(at: url)
            let restored = store.clipsToRestore(from: backup, existing: items)
            items.append(contentsOf: restored)
            sortAndPersist()
            let pins = backup.colors.map { colors.merge($0) } ?? 0
            if pins > 0 { persistColors() }
            let parts = [restored.isEmpty ? nil : "\(restored.count) clips", pins == 0 ? nil : "\(pins) colors"].compactMap { $0 }
            toastHUD.show(
                message: parts.isEmpty ? "Nothing to restore. You already have everything in it." : "Restored " + parts.joined(separator: " and "),
                symbol: "clock.arrow.circlepath"
            )
        } catch {
            Self.logger.error("Restore failed: \(error.localizedDescription, privacy: .public)")
            toastHUD.show(message: "That file isn’t a Pastability backup", symbol: "exclamationmark.triangle")
        }
    }

    func openBackupsFolder() {
        try? FileManager.default.createDirectory(at: store.backupDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.backupDirectory)
    }

    func requestAccessibilityPermission() {
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        let options = [promptKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    var launchAtLoginEnabled: Bool { SMAppService.mainApp.status == .enabled }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            Self.logger.error("Launch at login error: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Persistence Helpers

    private func trimHistoryIfNeeded() {
        guard settings.maxHistoryCount > 0 else { return }
        let unpinned = items.filter { !$0.isPinned }
        guard unpinned.count > settings.maxHistoryCount else { return }
        let sortedUnpinned = unpinned.sorted { $0.lastUsedAt > $1.lastUsedAt }
        let overflowIDs = Set(sortedUnpinned.dropFirst(settings.maxHistoryCount).map(\.id))
        for item in items where overflowIDs.contains(item.id) {
            store.deleteImage(named: item.imageFileName)
        }
        items.removeAll { overflowIDs.contains($0.id) }
    }

    private func sortAndPersist() {
        items.sort { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.createdAt > rhs.createdAt
        }
        persist()
    }

    private func persist() {
        do { try store.saveClips(items) }
        catch { Self.logger.error("Failed persisting clips: \(error.localizedDescription, privacy: .public)") }
    }

    private func persistSnippets() {
        do { try store.saveSnippets(snippets) }
        catch { Self.logger.error("Failed persisting snippets: \(error.localizedDescription, privacy: .public)") }
    }

    func persistColors() {
        do { try store.saveColors(colors) }
        catch { Self.logger.error("Failed persisting colors: \(error.localizedDescription, privacy: .public)") }
    }

    private func persistWorkspaces() {
        do { try store.saveWorkspaces(workspaces) }
        catch { Self.logger.error("Failed persisting workspaces: \(error.localizedDescription, privacy: .public)") }
    }

    private func pngRepresentation(of image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff)
        else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    private func seedWelcomeClips() {
        let now = Date()
        items = [
            ClipItem(
                createdAt: now,
                lastUsedAt: now,
                kind: .text,
                title: "Welcome to Pastability",
                textContent: "Everything you copy lands here. Click a card to copy it, or drag it into any app. The paper card is the one Return pastes.",
                sourceAppName: "Pastability",
                isPinned: true,
                tags: ["Welcome"],
                pasteCount: 1
            ),
            ClipItem(
                createdAt: now.addingTimeInterval(-900),
                lastUsedAt: now.addingTimeInterval(-900),
                kind: .color,
                title: "#2473D8",
                textContent: "#2473D8",
                sourceAppName: "Brand Palette",
                parsedColor: ParsedColor(red: 36 / 255, green: 115 / 255, blue: 216 / 255)
            ),
            ClipItem(
                createdAt: now.addingTimeInterval(-2400),
                lastUsedAt: now.addingTimeInterval(-2400),
                kind: .code,
                title: "let clean = SmartPasteEngine.apply(",
                textContent: "let clean = SmartPasteEngine.apply(\n    .stripURLTracking,\n    to: copiedURL\n)",
                sourceAppName: "Swift",
                codeLanguage: "Swift"
            )
        ]
        persist()
    }
}
