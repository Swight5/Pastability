import PastabilityCore
import SwiftUI

/// One way of looking at what you saved. Pastability sorts clips into most of these by itself.
nonisolated enum ClipGallery: Hashable, Sendable {
    case all, pinned, kind(ClipKind), snippets
    /// One you made. The older code and the saved files call these workspaces.
    case mine(UUID)
    /// The empty stack at the end that adds another.
    case new
}

struct GalleryInfo: Identifiable {
    let id: ClipGallery
    let title: String
    let symbol: String
    var dot: Color?
    var count = 0
    var latest: ClipItem?
}

extension PastabilityController {
    static let galleryKinds: [ClipKind] = [.text, .link, .code, .image, .file, .color]

    /// The gallery on the shelf.
    var gallery: ClipGallery {
        get {
            if islandTab == .snippets { return .snippets }
            if let activeWorkspaceID { return .mine(activeWorkspaceID) }
            if pinnedOnly { return .pinned }
            return selectedFilter.map { .kind($0.gallery) } ?? .all
        }
        set {
            islandTab = newValue == .snippets ? .snippets : .history
            pinnedOnly = newValue == .pinned
            if case .kind(let kind) = newValue { selectedFilter = kind } else { selectedFilter = nil }
            if case .mine(let id) = newValue { activeWorkspaceID = id } else { activeWorkspaceID = nil }
            activeTagFilter = nil
            selectedItemID = nil
        }
    }

    /// Every gallery with its count and newest clip.
    var galleries: [GalleryInfo] {
        var list = [GalleryInfo(id: .all, title: "All", symbol: "tray.full"), GalleryInfo(id: .pinned, title: "Pinned", symbol: "pin")]
        list += Self.galleryKinds.map { GalleryInfo(id: .kind($0), title: $0.displayName, symbol: $0.symbolName) }
        let firstOfMine = list.count
        list += workspaces.map { GalleryInfo(id: .mine($0.id), title: $0.name, symbol: "folder", dot: .workspace($0.accentHex)) }

        let places = Dictionary(uniqueKeysWithValues: list.enumerated().map { ($1.id, $0) })
        func add(_ item: ClipItem, to id: ClipGallery) {
            guard let place = places[id] else { return }
            list[place].count += 1
            if item.createdAt > list[place].latest?.createdAt ?? .distantPast { list[place].latest = item }
        }
        for item in items {
            add(item, to: .all)
            add(item, to: .kind(item.kind.gallery))
            if item.isPinned { add(item, to: .pinned) }
            if let id = item.workspaceID { add(item, to: .mine(id)) }
        }

        var saved = GalleryInfo(id: .snippets, title: "Snippets", symbol: "text.quote", count: snippets.count)
        saved.latest = snippets.first.map { ClipItem(kind: .text, title: $0.title, textContent: $0.body) }
        list.insert(saved, at: firstOfMine)
        return list
    }

    func openGallery(_ gallery: ClipGallery) {
        shelfShowsGalleries = false
        if gallery == .new {
            showingNewWorkspaceComposer = true
        } else {
            self.gallery = gallery
        }
    }

    /// Opens the overview with the current gallery in the middle, or goes back to it.
    func toggleGalleries() {
        shelfShowsGalleries.toggle()
        if shelfShowsGalleries {
            searchQuery = ""
            centeredGallery = gallery
        }
    }
}

// MARK: - The line of names

/// Every gallery that has something in it, by name. The paper highlight glides to the open one.
struct GalleryStrip: View {
    let controller: PastabilityController
    let open: (ClipGallery) -> Void

    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current = controller.shelfShowsGalleries ? nil : Optional(controller.gallery)
        let shown = controller.galleries.filter { $0.count > 0 || $0.id == .all || $0.id == current }
        GeometryReader { room in
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 1) {
                        ForEach(shown) { gallery in
                            GalleryTab(gallery: gallery, isOn: gallery.id == current, highlight: highlight) { open(gallery.id) }
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(minWidth: room.size.width)
                }
                .scrollIndicators(.never)
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 10)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 10)
                    }
                }
                .onChange(of: current) { _, id in
                    if let id { withAnimation(reduceMotion ? nil : Motion.glide) { proxy.scrollTo(id, anchor: .center) } }
                }
            }
        }
    }
}

private struct GalleryTab: View {
    let gallery: GalleryInfo
    let isOn: Bool
    let highlight: Namespace.ID
    let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let dot = gallery.dot { Circle().fill(dot).frame(width: 7, height: 7) }
                Text(gallery.title).foregroundStyle(isOn ? Brand.ink : (hover.isOn ? tone.text : tone.secondary))
                if isOn {
                    Text("\(gallery.count)").monospacedDigit().foregroundStyle(SlipTone.paper.secondary)
                        .contentTransition(.numericText())
                        .transition(.opacity)
                }
            }
            .font(.system(size: 12, weight: .bold))
            .fixedSize()
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background {
                if isOn { Capsule().fill(Brand.paper).matchedGeometryEffect(id: "highlight", in: highlight) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(DipButtonStyle(depth: 0.92))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityLabel("\(gallery.title), \(gallery.count)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - The overview

/// A gallery as a small stack of slips, with its newest clip on top. The one in the middle fans out.
struct GalleryStack: View {
    let gallery: GalleryInfo
    let controller: PastabilityController
    let isCentered: Bool
    let onOpen: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fan: Double = isCentered || hover.isOn ? 1 : 0.35
        Button(action: onOpen) {
            ZStack {
                if gallery.count > 2 { sheet(SlipTone.ink.surfaceHover).rotationEffect(.degrees(6 * fan)).offset(x: 5 * fan, y: 2) }
                if gallery.count > 1 { sheet(Brand.cobalt).rotationEffect(.degrees(-5 * fan)).offset(x: -4 * fan, y: 1) }
                face
            }
            .scaleEffect(0.93)
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.96))
        .animation(reduceMotion ? nil : Motion.peel, value: fan)
        .onHover { hover.isOn = $0 }
        .accessibilityLabel(gallery.id == .new ? "New Gallery" : "\(gallery.title), \(gallery.count)")
        .accessibilityHint(gallery.id == .new ? "" : "Opens the gallery")
    }

    private func sheet(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Brand.ink, lineWidth: 2))
    }

    @ViewBuilder
    private var face: some View {
        if let latest = gallery.latest {
            ShelfCardFace(match: SearchMatch(item: latest), controller: controller, isActive: isCentered, gallery: gallery)
                .background { sheet(SlipTone.ink.surface) }
        } else {
            let tone = isCentered ? SlipTone.paper : .ink
            VStack(spacing: 8) {
                Image(systemName: gallery.symbol).font(.system(size: 26, weight: .bold)).foregroundStyle(isCentered ? Brand.ink : Brand.orange)
                Text(gallery.title).font(.system(size: 14, weight: .heavy)).foregroundStyle(tone.text)
                if gallery.id != .new { Text("Empty").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tone.secondary) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tone.surface) }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isCentered ? Brand.ink.opacity(0.45) : tone.tertiary, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    .padding(isCentered ? 6 : 0)
            }
        }
    }
}
