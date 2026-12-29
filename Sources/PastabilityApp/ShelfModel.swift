import AppKit
import PastabilityCore
import SwiftUI

/// Where everything sits inside the shelf's window. The window is always the same size and never moves,
/// so opening the shelf is one smooth change of shape.
struct ShelfLayout: Equatable {
    var windowSize: CGSize
    /// Closed shape: the notch with an ear on each side, or a small tab.
    var tab: CGRect
    /// Left edge and width of the open shelf.
    var shelfX: CGFloat
    var shelfWidth: CGFloat
    /// Space the camera housing takes out of the top row. Zero on screens without one.
    var notchWidth: CGFloat
    var barHeight: CGFloat
    /// Another app has the notch, so the tab sits beside it.
    var isBeside: Bool

    static let ear: CGFloat = 38
    /// Room for a queue count or a pause sign next to the logo.
    static let badge: CGFloat = 28
    static let tallHeight: CGFloat = 500
    static var stage: StageGeometry {
        let look = Theme.shared.look
        return StageGeometry(card: ShelfCard.size, side: look.sideScale, gap: look.gap, lean: look.lean)
    }
    /// Leaning cards need a little more room at the foot.
    static var stageHeight: CGFloat { ShelfCard.size.height + 12 + Theme.shared.look.lean * 2 }

    /// The closed tab at another width. Beside another notch app, there is only room on the far side.
    func tab(width: CGFloat) -> CGRect {
        CGRect(x: isBeside ? tab.maxX - width : tab.minX, y: tab.minY, width: width, height: tab.height)
    }

    /// What a message needs besides its words: the logo, the camera if the notch is ours, and a symbol at the end.
    private var messageFrame: CGFloat { Self.ear + (isBeside ? 4 : notchWidth + 20) + 32 }
    func tab(saying words: String) -> CGRect { tab(width: messageFrame + TabWords.width(words)) }
    /// The longest a message gets. The tab and its shoulders have to stay inside the window.
    var longestWords: CGFloat { min(176, (isBeside ? tab.maxX : windowSize.width - tab.minX) - messageFrame - 8) }

    /// Used by snapshots, and until the real screen has been measured.
    static let preview = ShelfLayout(
        windowSize: CGSize(width: 780, height: 560), tab: CGRect(x: 259.5, y: 0, width: 261, height: 32),
        shelfX: 40, shelfWidth: 700, notchWidth: 185, barHeight: 32, isBeside: false
    )
}

/// The words in the closed tab. They are measured, because the tab is made as wide as they need.
enum TabWords {
    static let size: CGFloat = 11.5
    private static let font: NSFont = {
        let bold = NSFont.systemFont(ofSize: size, weight: .bold)
        return bold.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? bold
    }()

    static func width(_ words: String) -> CGFloat { ceil((words as NSString).size(withAttributes: [.font: font]).width) }

    /// Words that are too long lose their middle, so the end of a file name stays readable.
    static func fitted(_ words: String, to limit: CGFloat) -> String {
        guard width(words) > limit else { return words }
        let letters = Array(words)
        // Even the narrowest letters are about 3 points wide, so more than this never fits.
        for kept in stride(from: min(letters.count - 1, Int(limit / 3)), to: 0, by: -1) {
            let short = String(letters.prefix((kept + 1) / 2)) + "…" + String(letters.suffix(kept / 2))
            if width(short) <= limit { return short }
        }
        return "…"
    }
}

struct IncomingDrag: Equatable {
    var hasFiles: Bool
}

enum DropAction: CaseIterable {
    case keep, zip, airDrop
}

/// What fills the shelf instead of the gallery. These need more room, so the shelf grows for them.
enum ShelfPanel: Equatable {
    case transform, edit, detail, note, workspace, snippet, color
}

extension PastabilityController {
    // MARK: The closed tab

    /// The tab has more to show than the logo.
    var hasTabBadge: Bool { !pasteQueue.isEmpty || isPaused }

    /// The closed tab between messages. Beside another notch app it only fits the logo, so it grows for a badge.
    var closedTab: CGRect {
        shelfLayout.isBeside && hasTabBadge ? shelfLayout.tab(width: ShelfLayout.ear + ShelfLayout.badge) : shelfLayout.tab
    }

    // MARK: Order

    private var isSearching: Bool { !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Pinned clips wait on the left, the newest clip is in the middle, and older ones run off to the right.
    var shelfMatches: [SearchMatch] {
        let matches = filteredMatches
        guard !isSearching, !pinnedOnly else { return matches }
        return matches.filter(\.item.isPinned).reversed() + matches.filter { !$0.item.isPinned }
    }

    /// The clip in the middle: the selected one, or where the shelf starts.
    func shelfActive(in matches: [SearchMatch]) -> SearchMatch? {
        if let selected = matches.first(where: { $0.item.id == selectedItemID }) { return selected }
        guard !isSearching, !pinnedOnly else { return matches.first }
        return matches.first { !$0.item.isPinned } ?? matches.last
    }

    /// The Colors gallery is a wall to look around on instead of a row of cards.
    var showsColorGallery: Bool { !shelfShowsGalleries && gallery == .kind(.color) }
    /// Keys and Return work on single colors instead of clips.
    var showsColorWall: Bool { showsColorGallery && wall.side != .copied }

    func moveShelf(by delta: Int) {
        if showsColorWall { return stepColor(columns: delta) }
        if shelfShowsGalleries {
            let stacks = galleries.map(\.id) + [.new]
            guard let index = stacks.firstIndex(of: centeredGallery ?? .all) else { return }
            centeredGallery = stacks[min(max(index + delta, 0), stacks.count - 1)]
        } else if islandTab == .snippets {
            let snippets = filteredSnippets
            guard let index = snippets.firstIndex(where: { $0.id == selectedSnippetID }) ?? snippets.indices.first else { return }
            selectedSnippetID = snippets[min(max(index + delta, 0), snippets.count - 1)].id
        } else {
            let matches = shelfMatches
            moveSelection(by: delta, from: shelfActive(in: matches), in: matches)
        }
    }

    /// The clips ⌃⌘1 to ⌃⌘9 paste: the newest one and those to its right. Pinned clips have their own side.
    var quickPasteItems: [ClipItem] {
        Array(items.filter { !$0.isPinned }.sorted { $0.createdAt > $1.createdAt }.prefix(9))
    }

    func quickPaste(_ number: Int) {
        let recent = quickPasteItems
        guard recent.indices.contains(number - 1) else {
            toastHUD.show(message: "There’s no clip number \(number) yet", symbol: "tray")
            return
        }
        rememberFrontmostAppIfExternal()
        pasteItem(recent[number - 1])
    }

    // MARK: Size

    /// The shelf is as tall as what it shows.
    var shelfOpenHeight: CGFloat {
        switch shelfPanel {
        case .transform, .edit, .detail: return ShelfLayout.tallHeight
        case .note, .snippet: return 330
        case .workspace: return 330
        case .color: return 392
        case nil: break
        }
        if showsColorWall { return ShelfLayout.tallHeight }
        return shelfLayout.barHeight + 40 + (showsColorGallery ? 36 : 0) + ShelfLayout.stageHeight + 12 + shelfTrayHeight
    }

    /// Undo, selection and the paste queue each add a bar under the cards.
    var shelfTrayHeight: CGFloat {
        let bars = [latestUndo != nil, isSelectionMode, !pasteQueue.isEmpty].count { $0 }
        return bars == 0 ? 0 : CGFloat(bars) * 50 + 4
    }

    // MARK: Panels

    var shelfPanel: ShelfPanel? {
        if transformSurface == .island { return .transform }
        if isEditingSelectedClip { return .edit }
        if showingQuickNoteComposer { return .note }
        if showingNewWorkspaceComposer { return .workspace }
        if showingNewSnippetComposer { return .snippet }
        if wall.draft != nil, wall.draftSurface == .island { return .color }
        if shelfDetailOpen { return .detail }
        return nil
    }

    func closeShelfPanel() {
        switch shelfPanel {
        case .transform: transformSurface = nil
        case .edit: isEditingSelectedClip = false
        case .note: showingQuickNoteComposer = false
        case .workspace: showingNewWorkspaceComposer = false
        case .snippet: showingNewSnippetComposer = false
        case .color: wall.draft = nil
        case .detail:
            shelfDetailOpen = false
            qrPreviewClipID = nil
        case nil: break
        }
    }

    // MARK: Dropping things in

    /// Saves whatever was dropped. Each file gets its own card, so it can be dragged out again on its own.
    @discardableResult
    func acceptDrop(from pasteboard: NSPasteboard, action: DropAction = .keep) -> Bool {
        let files = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !files.isEmpty {
            switch action {
            case .zip: compressToZip(files)
            case .airDrop: airDrop(files)
            case .keep:
                if files.count > 10 {
                    ingestDroppedURLs(files)
                } else {
                    for file in files.reversed() { ingestDroppedURLs([file]) }
                    if files.count > 1 { setCompleted("\(files.count) files kept", symbol: "folder.badge.plus") }
                }
            }
            return true
        }
        if let text = pasteboard.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var clip = ClipClassifier.classifyText(text, sourceAppName: "Dropped", sourceBundleID: nil)
            clip.workspaceID = activeWorkspaceID
            insertOrBump(clip)
            setCompleted("\(clip.kind.singularName) kept", symbol: clip.kind.symbolName)
            return true
        }
        if let image = NSImage(pasteboard: pasteboard) {
            ingestDroppedImage(image)
            return true
        }
        return false
    }

    func airDrop(_ files: [URL]) {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: files) else {
            toastHUD.show(message: "AirDrop isn’t available right now", symbol: "exclamationmark.triangle")
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: files)
    }
}
