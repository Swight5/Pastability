import AppKit
import PastabilityCore
import QuickLookThumbnailing
import SwiftUI

extension ClipItem {
    /// What this clip hands over when it is dragged into another app. A clip of several files gives all of them.
    func dragWriters(store: LocalVaultStore) -> [any NSPasteboardWriting] {
        let existing = fileURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
        switch kind {
        case .file:
            if !existing.isEmpty { return existing.map { $0 as NSURL } }
        case .image, .screenshot:
            if let original = existing.first { return [original as NSURL] }
            if let imageFileName, let named = DragExports.copy(of: store.imageURL(for: imageFileName), named: title) { return [named as NSURL] }
        case .link:
            if let url = URL(string: textContent.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme != nil {
                let item = NSPasteboardItem()
                item.setString(url.absoluteString, forType: .URL)
                item.setString(textContent, forType: .string)
                return [item]
            }
        case .text, .code, .color:
            break
        }
        return [(textContent.isEmpty ? title : textContent) as NSString]
    }
}

extension ClipItem {
    /// The same for the studio, where macOS carries one item per drag.
    func dragProvider(store: LocalVaultStore) -> NSItemProvider {
        switch dragWriters(store: store).first {
        case let url as NSURL: NSItemProvider(contentsOf: url as URL) ?? NSItemProvider(object: url)
        case let text as NSString: NSItemProvider(object: text)
        default: NSItemProvider(object: (textContent.isEmpty ? title : textContent) as NSString)
        }
    }
}

/// Saved images are stored under an ID. Dragged into a folder, they should arrive with a readable name.
enum DragExports {
    private static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Pastability Drags", isDirectory: true)

    static func clear() { try? FileManager.default.removeItem(at: folder) }

    static func copy(of source: URL, named title: String) -> URL? {
        let own = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let safe = title.components(separatedBy: CharacterSet(charactersIn: "/:\\\n\r")).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let target = own.appendingPathComponent(String((safe.isEmpty ? "Image" : safe).prefix(60)) + ".png")
        do {
            try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: target)
            return target
        } catch {
            return nil
        }
    }
}

/// Runs a drag out of the app. It outlives the card it started from, so the shelf can close while you are still dragging.
final class ClipDragger: NSObject, NSDraggingSource {
    static let shared = ClipDragger()
    #if DEBUG
    /// Receives the clips instead of starting a system drag.
    var testHook: (([ClipItem]) -> Void)?
    #endif
    private weak var controller: PastabilityController?

    func begin(_ items: [ClipItem], controller: PastabilityController, from view: NSView, event: NSEvent) {
        #if DEBUG
        if let testHook { return testHook(items) }
        #endif
        guard let host = view.window?.contentView else { return }
        let writers = items.flatMap { $0.dragWriters(store: controller.store) }
        guard !writers.isEmpty else { return }
        self.controller = controller
        controller.isDraggingOut = true

        let point = host.convert(event.locationInWindow, from: nil)
        let picture = Self.picture(for: items, controller: controller)
        let size = picture?.size ?? NSSize(width: 64, height: 64)
        let frame = NSRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height)
        let dragging = writers.enumerated().map { index, writer in
            let item = NSDraggingItem(pasteboardWriter: writer)
            // One picture stands for the whole stack.
            item.setDraggingFrame(frame, contents: index == 0 ? picture : nil)
            return item
        }
        let session = host.beginDraggingSession(with: dragging, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = .none
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .generic, .link] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        controller?.isDraggingOut = false
    }

    /// The card itself, tilted as if picked up by a corner.
    private static func picture(for items: [ClipItem], controller: PastabilityController) -> NSImage? {
        guard let first = items.first else { return nil }
        let view = ZStack {
            if items.count > 1 {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.cobalt)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Brand.ink, lineWidth: 2.5))
                    .frame(width: ShelfCard.size.width, height: ShelfCard.size.height)
                    .rotationEffect(.degrees(-5))
            }
            ShelfCardFace(
                match: SearchMatch(item: first),
                controller: controller, isActive: true, copyOffset: 1
            )
            .frame(width: ShelfCard.size.width, height: ShelfCard.size.height)
            .rotationEffect(.degrees(3))
            if items.count > 1 {
                Text("\(items.count)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Brand.ink)
                    .frame(minWidth: 26, minHeight: 26)
                    .background(Brand.orange, in: Circle())
                    .overlay(Circle().stroke(Brand.ink, lineWidth: 2))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .padding(14)
        .fontDesign(.rounded)
        .symbolRenderingMode(.monochrome)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.nsImage
    }
}

/// Clicks, double-clicks and drags for one card. SwiftUI's own drag can only carry a single file.
struct CardInteraction: NSViewRepresentable {
    let onClick: (NSEvent.ModifierFlags) -> Void
    let onDoubleClick: () -> Void
    let onDrag: (NSView, NSEvent) -> Void

    func makeNSView(context: Context) -> CardInteractionView { CardInteractionView() }

    func updateNSView(_ view: CardInteractionView, context: Context) {
        view.onClick = onClick
        view.onDoubleClick = onDoubleClick
        view.onDrag = onDrag
    }
}

final class CardInteractionView: NSView {
    var onClick: (NSEvent.ModifierFlags) -> Void = { _ in }
    var onDoubleClick: () -> Void = {}
    var onDrag: (NSView, NSEvent) -> Void = { _, _ in }
    private var start: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func isAccessibilityElement() -> Bool { false }

    /// Secondary clicks pass through to the card's own context menu.
    override func hitTest(_ point: NSPoint) -> NSView? {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseDown || event.type == .rightMouseUp
            || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) { return nil }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let start, hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4 else { return }
        self.start = nil
        onDrag(self, event)
    }

    override func mouseUp(with event: NSEvent) {
        guard start != nil else { return }
        start = nil
        if event.clickCount == 2 { onDoubleClick() } else if event.clickCount == 1 { onClick(event.modifierFlags) }
    }
}

// MARK: - File previews

/// Quick Look pictures of files, made once and kept while the app runs.
final class FileThumbnail: ObservableObject {
    @Published private(set) var image: NSImage?
    private static let cache = NSCache<NSString, NSImage>()

    func load(_ url: URL, side: CGFloat) async {
        if let cached = Self.cache.object(forKey: url.path as NSString) {
            image = cached
            return
        }
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: side, height: side), scale: 2, representationTypes: .thumbnail
        )
        guard let made = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return }
        Self.cache.setObject(made.nsImage, forKey: url.path as NSString)
        image = made.nsImage
    }
}

struct FilePreview: View {
    let url: URL
    let side: CGFloat
    @StateObject private var thumbnail = FileThumbnail()

    var body: some View {
        Group {
            if let image = thumbnail.image {
                Image(nsImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Brand.ink.opacity(0.7), lineWidth: 1))
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().scaledToFit()
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
        .task(id: url) { await thumbnail.load(url, side: side) }
    }
}
