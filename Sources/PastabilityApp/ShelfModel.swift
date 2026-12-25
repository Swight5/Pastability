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
    static let tallHeight: CGFloat = 500
    static let galleryHeight: CGFloat = ShelfCard.size.height + 34

    /// Used by snapshots, and until the real screen has been measured.
    static let preview = ShelfLayout(
        windowSize: CGSize(width: 840, height: 560), tab: CGRect(x: 289.5, y: 0, width: 261, height: 32),
        shelfX: 40, shelfWidth: 760, notchWidth: 185, barHeight: 32, isBeside: false
    )
}

struct IncomingDrag: Equatable {
    var hasFiles: Bool
}

enum DropAction: CaseIterable {
    case keep, zip, airDrop
}

/// Clips from one day.
struct ShelfSection: Identifiable {
    let title: String
    let detail: String?
    var matches: [SearchMatch]
    var id: String { title + (detail ?? "") }
}

/// What fills the shelf instead of the gallery. These need more room, so the shelf grows for them.
enum ShelfPanel: Equatable {
    case transform, edit, detail, note, workspace, snippet
}

extension PastabilityController {
    // MARK: Order

    /// The shelf runs newest first. Pinned clips keep their place in time; the Pinned filter gathers them.
    var shelfMatches: [SearchMatch] {
        let matches = filteredMatches
        guard searchQuery.trimmingCharacters(in: .whitespaces).isEmpty, sortOrder == .newest else { return matches }
        return matches.sorted { $0.item.createdAt > $1.item.createdAt }
    }

    /// The clips ⌃⌘1 to ⌃⌘9 paste.
    var quickPasteItems: [ClipItem] {
        Array(items.sorted { $0.createdAt > $1.createdAt }.prefix(9))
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

    func shelfSections(of matches: [SearchMatch], now: Date = Date()) -> [ShelfSection] {
        guard !matches.isEmpty else { return [] }
        if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty { return [ShelfSection(title: "Best matches", detail: nil, matches: matches)] }
        switch sortOrder {
        case .mostUsed: return [ShelfSection(title: "Most used", detail: nil, matches: matches)]
        case .recentlyUsed: return [ShelfSection(title: "Recently used", detail: nil, matches: matches)]
        case .newest, .oldest: break
        }
        var sections: [ShelfSection] = []
        for match in matches {
            let (title, detail) = Self.dayTitle(match.item.createdAt, now: now)
            if sections.last?.title == title, sections.last?.detail == detail {
                sections[sections.count - 1].matches.append(match)
            } else {
                sections.append(ShelfSection(title: title, detail: detail, matches: [match]))
            }
        }
        return sections
    }

    private static func dayTitle(_ date: Date, now: Date) -> (String, String?) {
        let calendar = Calendar.current
        let short = date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        if calendar.isDate(date, inSameDayAs: now) { return ("Today", short) }
        if calendar.isDate(date, inSameDayAs: now.addingTimeInterval(-86_400)) { return ("Yesterday", short) }
        if let week = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)), date >= week {
            return (date.formatted(.dateTime.weekday(.wide)), date.formatted(.dateTime.month(.abbreviated).day()))
        }
        return (date.formatted(.dateTime.month(.wide)), date.formatted(.dateTime.year()))
    }

    // MARK: Size

    /// The shelf is as tall as what it shows.
    var shelfOpenHeight: CGFloat {
        switch shelfPanel {
        case .transform, .edit, .detail: return ShelfLayout.tallHeight
        case .note, .snippet: return 330
        case .workspace: return 260
        case nil: break
        }
        return shelfLayout.barHeight + 46 + ShelfLayout.galleryHeight + 16 + shelfTrayHeight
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
