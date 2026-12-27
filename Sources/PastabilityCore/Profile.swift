import Foundation

/// The answers from the quiz, and what Pastability makes of them.
public struct Profile: Codable, Sendable, Equatable {
    public enum Purpose: String, Codable, Sendable, CaseIterable, Identifiable {
        case writing, coding, design, study, work, money, research, posting, fun
        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .writing: "Writing"
            case .coding: "Coding"
            case .design: "Design"
            case .study: "Studying"
            case .work: "Office work"
            case .money: "Shopping & bills"
            case .research: "Research"
            case .posting: "Posting online"
            case .fun: "Just for fun"
            }
        }

        /// What people doing this copy most, best first.
        var kinds: [ClipKind] {
            switch self {
            case .writing: [.text, .link, .file]
            case .coding: [.code, .text, .link]
            case .design: [.color, .image, .link]
            case .study: [.text, .image, .link]
            case .work: [.text, .file, .link]
            case .money: [.link, .image, .text]
            case .research: [.link, .text, .file]
            case .posting: [.image, .link, .text]
            case .fun: [.image, .link, .text]
            }
        }

        /// A gallery to start with.
        var gallery: (name: String, hex: String, sticker: String) {
            switch self {
            case .writing: ("Drafts", "#C9372C", "pencil")
            case .coding: ("Dev", "#E87E24", "robot")
            case .design: ("Inspiration", "#8A63D2", "palette")
            case .study: ("Class Notes", "#2473D8", "book")
            case .work: ("Work", "#A8703F", "briefcase")
            case .money: ("Receipts", "#2EC47A", "cash")
            case .research: ("Research", "#3FA7D6", "magnifier")
            case .posting: ("Posts", "#FF6FA5", "chat")
            case .fun: ("Fun", "#8A63D2", "gamepad")
            }
        }
    }

    public enum Energy: String, Codable, Sendable, CaseIterable, Identifiable {
        case calm, lively, loud
        public var id: String { rawValue }
    }

    public enum Opening: String, Codable, Sendable, CaseIterable, Identifiable {
        case pointer, keys, both
        public var id: String { rawValue }
    }

    public static let kinds: [ClipKind] = [.text, .link, .code, .image, .file, .color]

    public var purposes: [Purpose] = []
    /// What you copy, most often first.
    public var order: [ClipKind] = Profile.kinds
    /// Your colors, favorite first. The first is for highlights, the second for the sheet behind a card, the third for the dash.
    public var colors: [String] = []
    public var energy = Energy.lively
    public var opening = Opening.both

    public init() {}

    enum CodingKeys: String, CodingKey { case purposes, order, colors, energy, opening }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        purposes = c.value(.purposes, or: [])
        order = c.value(.order, or: Self.kinds)
        colors = c.value(.colors, or: [])
        energy = c.value(.energy, or: .lively)
        opening = c.value(.opening, or: .both)
    }

    /// A first guess at the order, from what you use Pastability for. Earlier picks count more.
    public static func suggestedOrder(for purposes: [Purpose]) -> [ClipKind] {
        var score = Dictionary(uniqueKeysWithValues: kinds.enumerated().map { ($1, -Double($0) * 0.01) })
        for (place, purpose) in purposes.enumerated() {
            let weight = 1 / (1 + Double(place) * 0.35)
            for (rank, kind) in purpose.kinds.enumerated() { score[kind, default: 0] += weight * Double(3 - rank) }
        }
        return kinds.sorted { score[$0, default: 0] > score[$1, default: 0] }
    }

    /// The galleries on the shelf, from left to right.
    public var galleryOrder: [String] {
        var keys = ["all"] + order.map(\.rawValue)
        keys.insert("pinned", at: min(3, keys.count))
        // Whoever types the same things often gets to their snippets sooner.
        let typesALot = !Set(purposes).isDisjoint(with: [.writing, .work, .coding])
        keys.insert("snippets", at: typesALot ? min(5, keys.count) : keys.count)
        return keys
    }

    /// The settings with these answers applied. Everything the quiz doesn't ask about stays as it was.
    public func applied(to settings: PastabilitySettings) -> PastabilitySettings {
        var settings = settings
        var look = settings.look
        let standard = ShelfLook()
        look.galleryOrder = galleryOrder
        look.accentHex = colors.first ?? standard.accentHex
        look.copyHex = colors.dropFirst().first ?? [standard.copyHex, standard.accentHex].first { !Self.close($0, look.accentHex) } ?? standard.copyHex
        look.dashHex = colors.dropFirst(2).first ?? [standard.dashHex, "#FFC93C"].first { !Self.close($0, look.accentHex) } ?? standard.dashHex
        if let favorite = colors.first.flatMap(ParsedColor.init(hex:)) { look.wallHue = favorite.oklch.hue }
        switch energy {
        case .calm: (look.dots, look.lean, look.bounce, look.bursts) = (0.2, 0, 0.1, false)
        case .lively: (look.dots, look.lean, look.bounce, look.bursts) = (standard.dots, standard.lean, standard.bounce, true)
        case .loud: (look.dots, look.lean, look.bounce, look.bursts) = (1, 4, 0.9, true)
        }
        settings.look = look.tidied
        settings.islandAutoExpandOnHover = opening != .keys
        settings.profile = self
        return settings
    }

    private static func close(_ a: String, _ b: String) -> Bool {
        guard let a = ParsedColor(hex: a), let b = ParsedColor(hex: b) else { return false }
        return a.difference(from: b) < 12
    }

    /// Galleries for what you do, in place of the starter ones you never used. Yours are never touched.
    public func galleries(replacing current: [WorkspaceItem], inUse: Set<UUID>) -> [WorkspaceItem] {
        let starters = Set(WorkspaceItem.starterWorkspaces.map(\.name)).union(Purpose.allCases.map(\.gallery.name))
        let kept = current.filter { inUse.contains($0.id) || !starters.contains($0.name) }
        let names = Set(kept.map { $0.name.lowercased() })
        let fresh = purposes.prefix(4).map(\.gallery).filter { !names.contains($0.name.lowercased()) }
            .map { WorkspaceItem(name: $0.name, accentHex: $0.hex, symbolName: "folder", sticker: $0.sticker) }
        return purposes.isEmpty ? current : kept + fresh
    }
}
