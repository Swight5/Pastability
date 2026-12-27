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

extension ClipGallery {
    /// How a gallery is written in the settings file.
    var key: String {
        switch self {
        case .all: "all"
        case .pinned: "pinned"
        case .kind(let kind): kind.rawValue
        case .snippets: "snippets"
        case .mine(let id): "mine:\(id.uuidString)"
        case .new: "new"
        }
    }
}

struct GalleryInfo: Identifiable {
    let id: ClipGallery
    let title: String
    let symbol: String
    let doodle: Doodle
    /// Its own ink: the dots behind the shelf, the edge of its label and the foot of its cards.
    let ink: Color
    /// Set for galleries of yours, which show their color when stickers are off.
    var dot: Color?
    var count = 0
    var latest: ClipItem?

    var key: String { id.key }
}

extension ClipKind {
    var doodle: Doodle {
        switch self {
        case .text: .note
        case .link: .chain
        case .code: .code
        case .color: .palette
        case .image, .screenshot: .photo
        case .file: .folder
        }
    }

    var ink: Color {
        switch self {
        case .text: Color(hex: 0xFFC93C)
        case .link: Color(hex: 0x4C93F0)
        case .code: Color(hex: 0x2EC47A)
        case .color: Color(hex: 0xA06BFF)
        case .image, .screenshot: Color(hex: 0x63C5F0)
        case .file: Color(hex: 0xF09A3E)
        }
    }
}

extension WorkspaceItem {
    /// The sticker that was picked, or one that fits what older versions saved.
    var doodle: Doodle {
        if let picked = sticker.flatMap(Doodle.init(rawValue:)) { return picked }
        switch symbolName {
        case "briefcase.fill": return .briefcase
        case "terminal.fill": return .robot
        case "paintpalette.fill": return .brush
        case "tray.and.arrow.down.fill": return .box
        default: return .folder
        }
    }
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

    /// The galleries on show, in your order.
    var galleries: [GalleryInfo] {
        let hidden = Set(settings.look.hiddenGalleries)
        return allGalleries.filter { !hidden.contains($0.key) || $0.id == .all }
    }

    /// Every gallery with its count and newest clip, in your order.
    var allGalleries: [GalleryInfo] {
        let look = settings.look
        func info(_ id: ClipGallery, _ title: String, _ symbol: String, _ doodle: Doodle, _ ink: Color) -> GalleryInfo {
            GalleryInfo(id: id, title: title, symbol: symbol, doodle: look.stickers[id.key].flatMap(Doodle.init(rawValue:)) ?? doodle, ink: ink)
        }
        var list = [info(.all, "All", "tray.full", .stack, Brand.orange), info(.pinned, "Pinned", "pin", .pin, Theme.shared.dashOnInk)]
        list += Self.galleryKinds.map { info(.kind($0), $0.displayName, $0.symbolName, $0.doodle, $0.ink) }
        let firstOfMine = list.count
        list += workspaces.map {
            GalleryInfo(id: .mine($0.id), title: $0.name, symbol: "folder", doodle: $0.doodle, ink: .workspace($0.accentHex), dot: .workspace($0.accentHex))
        }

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
        if let place = places[.kind(.color)] { list[place].count += colors.pins.count }

        var saved = info(.snippets, "Snippets", "text.quote", .scissors, Color(hex: 0xFF6FA5))
        saved.count = snippets.count
        saved.latest = snippets.first.map { ClipItem(kind: .text, title: $0.title, textContent: $0.body) }
        list.insert(saved, at: firstOfMine)

        let order = look.ordered(list.map(\.key))
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return list.sorted { rank[$0.key, default: 0] < rank[$1.key, default: 0] }
    }

    static let newGallery = GalleryInfo(id: .new, title: "New Gallery", symbol: "plus", doodle: .plus, ink: Color(hex: 0xF08D36))

    /// The ink of the open gallery, without counting every clip again.
    var galleryInk: Color {
        switch gallery {
        case .all, .new: Brand.orange
        case .pinned: Theme.shared.dashOnInk
        case .kind(let kind): kind.ink
        case .snippets: Color(hex: 0xFF6FA5)
        case .mine(let id): workspaces.first { $0.id == id }.map { Color.workspace($0.accentHex) } ?? Brand.orange
        }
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
        let shown = controller.galleries.filter { $0.count > 0 || $0.id == .all || $0.id == .kind(.color) || $0.id == current }
        GeometryReader { room in
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 2) {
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

/// What stands for a gallery next to its name: a sticker, a symbol, or a dot in its color.
struct GalleryIcon: View {
    let gallery: GalleryInfo
    var size: CGFloat = 19
    var isOn = false
    var isHovered = false
    var color: Color?

    var body: some View {
        switch Theme.shared.look.icons {
        case .stickers:
            PerkyDoodle(doodle: gallery.doodle, size: size, edge: !isOn, isOn: isOn, isHovered: isHovered)
        case .symbols:
            Image(systemName: gallery.symbol).font(.system(size: size * 0.58, weight: .bold))
                .foregroundStyle(isOn ? (color ?? Brand.ink) : gallery.ink).frame(width: size * 0.9)
        case .none:
            if let dot = gallery.dot { Circle().fill(dot).frame(width: 7, height: 7) }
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
        let look = Theme.shared.look
        let namesShow = look.showsNames || look.icons == .none || isOn
        Button(action: action) {
            HStack(spacing: 4) {
                GalleryIcon(gallery: gallery, isOn: isOn, isHovered: hover.isOn)
                if namesShow {
                    Text(gallery.title).foregroundStyle(isOn ? Brand.ink : (hover.isOn ? tone.text : tone.secondary))
                }
                if isOn {
                    Text("\(gallery.count)").monospacedDigit().foregroundStyle(SlipTone.paper.secondary)
                        .contentTransition(.numericText())
                        .transition(.opacity)
                }
            }
            .font(.slip(12, weight: .bold))
            .fixedSize()
            .padding(.leading, look.icons == .stickers ? 5 : 9)
            .padding(.trailing, namesShow ? 9 : 5)
            .frame(height: 25)
            .background {
                if isOn { GalleryLabel(ink: gallery.ink).matchedGeometryEffect(id: "highlight", in: highlight) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(DipButtonStyle(depth: 0.92))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .help(namesShow ? "" : gallery.title)
        .accessibilityLabel("\(gallery.title), \(gallery.count)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A paper label with an edge in the gallery's ink, like a sticker on a folder.
struct GalleryLabel: View {
    let ink: Color
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(ink).offset(x: 1.5, y: 2)
            shape.fill(Brand.paper)
        }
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
        let shape = RoundedRectangle(cornerRadius: Brand.corner, style: .continuous)
        return shape.fill(color).overlay(shape.stroke(Brand.ink, lineWidth: Brand.outline * 0.8))
    }

    @ViewBuilder
    private var face: some View {
        if let latest = gallery.latest {
            ShelfCardFace(match: SearchMatch(item: latest), controller: controller, isActive: isCentered, gallery: gallery)
                .background { sheet(SlipTone.ink.surface) }
        } else {
            let tone = isCentered ? SlipTone.paper : .ink
            VStack(spacing: 7) {
                if Theme.shared.look.icons == .stickers {
                    PerkyDoodle(doodle: gallery.doodle, size: 46, edge: !isCentered, isOn: isCentered, isHovered: hover.isOn)
                } else {
                    Image(systemName: gallery.symbol).font(.system(size: 26, weight: .bold)).foregroundStyle(isCentered ? Brand.ink : Brand.orangeOnInk)
                }
                Text(gallery.title).font(.slip(14, weight: .heavy)).foregroundStyle(tone.text)
                if gallery.id != .new { Text(gallery.count > 0 ? "\(gallery.count) saved" : "Empty").font(.slip(11.5, weight: .semibold)).foregroundStyle(tone.secondary) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { RoundedRectangle(cornerRadius: Brand.corner, style: .continuous).fill(tone.surface) }
            .overlay {
                RoundedRectangle(cornerRadius: Brand.corner, style: .continuous)
                    .strokeBorder(isCentered ? Brand.ink.opacity(0.45) : tone.tertiary, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    .padding(isCentered ? 6 : 0)
            }
        }
    }
}
