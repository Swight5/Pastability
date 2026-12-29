import Foundation

/// How the shelf looks and moves. Every number is kept inside a range where nothing overlaps or disappears.
public struct ShelfLook: Codable, Equatable, Sendable {
    /// What stands for a gallery: a sticker, a plain symbol, or only its name.
    public enum Icons: String, Codable, Sendable, CaseIterable { case stickers, symbols, none }

    /// The logo, in one of its outfits.
    public enum Logo: String, Codable, Sendable, CaseIterable {
        case original, night, blueprint, sunday, noodle, pixel

        public var title: String {
            switch self {
            case .original: "Original"
            case .night: "Night Shift"
            case .blueprint: "Blueprint"
            case .sunday: "Sunday Comic"
            case .noodle: "Al Dente"
            case .pixel: "8-Bit"
            }
        }
    }

    public var logo = Logo.original

    // Inks
    /// The folded corner, main buttons and highlights.
    public var accentHex = "#E87E24"
    /// The sheet behind the front card.
    public var copyHex = "#2473D8"
    /// The dash that marks what is on the clipboard.
    public var dashHex = "#C9372C"
    /// The front card.
    public var paperHex = "#F6F3EC"

    // Cards
    public var shelfWidth = 700.0
    public var cardWidth = 190.0
    public var cardHeight = 164.0
    /// The size of the cards at the sides, next to the one in the middle.
    public var sideScale = 0.56
    public var gap = 10.0
    public var corner = 14.0
    public var outline = 2.5
    /// Degrees each card turns as it moves away from the middle.
    public var lean = 2.0
    public var textScale = 1.0

    // Print
    /// Comic dots, from none to full.
    public var dots = 0.6
    public var icons = Icons.stickers
    public var showsNames = true
    public var showsNumbers = true
    public var showsDetails = true
    /// "SNAG!" and friends when a clip is copied.
    public var bursts = true

    // Motion
    public var speed = 1.0
    public var bounce = 0.5
    /// Seconds the pointer rests on the notch before the shelf opens, and is away before it closes.
    public var openDelay = 0.12
    public var closeDelay = 0.35

    // Galleries
    public var galleryOrder: [String] = []
    public var hiddenGalleries: [String] = []
    /// Stickers picked for the built-in galleries.
    public var stickers: [String: String] = [:]
    /// The hue in the middle of the color wall, in degrees.
    public var wallHue = 180.0

    public init() {}

    enum CodingKeys: String, CodingKey {
        case logo, accentHex, copyHex, dashHex, paperHex, shelfWidth, cardWidth, cardHeight, sideScale, gap, corner, outline, lean, textScale
        case dots, icons, showsNames, showsNumbers, showsDetails, bursts, speed, bounce, openDelay, closeDelay
        case galleryOrder, hiddenGalleries, stickers, wallHue
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        logo = c.value(.logo, or: logo)
        accentHex = c.value(.accentHex, or: accentHex)
        copyHex = c.value(.copyHex, or: copyHex)
        dashHex = c.value(.dashHex, or: dashHex)
        paperHex = c.value(.paperHex, or: paperHex)
        shelfWidth = c.value(.shelfWidth, or: shelfWidth)
        cardWidth = c.value(.cardWidth, or: cardWidth)
        cardHeight = c.value(.cardHeight, or: cardHeight)
        sideScale = c.value(.sideScale, or: sideScale)
        gap = c.value(.gap, or: gap)
        corner = c.value(.corner, or: corner)
        outline = c.value(.outline, or: outline)
        lean = c.value(.lean, or: lean)
        textScale = c.value(.textScale, or: textScale)
        dots = c.value(.dots, or: dots)
        icons = c.value(.icons, or: icons)
        showsNames = c.value(.showsNames, or: showsNames)
        showsNumbers = c.value(.showsNumbers, or: showsNumbers)
        showsDetails = c.value(.showsDetails, or: showsDetails)
        bursts = c.value(.bursts, or: bursts)
        speed = c.value(.speed, or: speed)
        bounce = c.value(.bounce, or: bounce)
        openDelay = c.value(.openDelay, or: openDelay)
        closeDelay = c.value(.closeDelay, or: closeDelay)
        galleryOrder = c.value(.galleryOrder, or: galleryOrder)
        hiddenGalleries = c.value(.hiddenGalleries, or: hiddenGalleries)
        stickers = c.value(.stickers, or: stickers)
        wallHue = c.value(.wallHue, or: wallHue)
        self = tidied
    }

    /// The limits. Sliders use them, and so does anything read from a file.
    public static let limits: [PartialKeyPath<ShelfLook> & Sendable: ClosedRange<Double>] = [
        \.shelfWidth: 560...1000, \.cardWidth: 150...240, \.cardHeight: 130...210, \.sideScale: 0.4...0.95, \.gap: 2...28,
        \.corner: 0...24, \.outline: 1...4, \.lean: 0...6, \.textScale: 0.9...1.15, \.dots: 0...1, \.speed: 0.6...1.6, \.bounce: 0...1,
        \.openDelay: 0...0.6, \.closeDelay: 0.1...1.5, \.wallHue: 0...360
    ]

    /// The same look with every value inside its limits and every color readable.
    public var tidied: ShelfLook {
        var look = self
        let numbers: [WritableKeyPath<ShelfLook, Double> & Sendable] = [
            \.shelfWidth, \.cardWidth, \.cardHeight, \.sideScale, \.gap, \.corner, \.outline, \.lean, \.textScale,
            \.dots, \.speed, \.bounce, \.openDelay, \.closeDelay, \.wallHue
        ]
        for path in numbers {
            if let range = Self.limits[path] { look[keyPath: path] = look[keyPath: path].isFinite ? look[keyPath: path].clamped(to: range) : ShelfLook()[keyPath: path] }
        }
        let standard = ShelfLook()
        func ink(_ hex: String, or fallback: String, _ range: ClosedRange<Double>) -> String {
            guard let color = ParsedColor(hex: hex), color.alpha > 0.99 else { return fallback }
            return color.clamped(lightness: range).hexString
        }
        // Dark enough to show on paper and light enough to show on black.
        look.accentHex = ink(accentHex, or: standard.accentHex, 0.52...0.9)
        look.copyHex = ink(copyHex, or: standard.copyHex, 0.4...0.86)
        look.dashHex = ink(dashHex, or: standard.dashHex, 0.4...0.8)
        look.paperHex = ink(paperHex, or: standard.paperHex, 0.9...1)
        return look
    }

    /// Puts gallery keys in the saved order. Ones the order doesn't know yet follow in the order they came.
    public func ordered(_ keys: [String]) -> [String] {
        let known = galleryOrder.filter(keys.contains)
        return known + keys.filter { !known.contains($0) }
    }

    /// Copies only the inks and the print style, so a preset never touches sizes or gallery order.
    public func wearing(_ preset: LookPreset) -> ShelfLook {
        var look = self
        (look.accentHex, look.copyHex, look.dashHex, look.paperHex) = (preset.accent, preset.copy, preset.dash, preset.paper)
        (look.dots, look.outline, look.lean, look.corner) = (preset.dots, preset.outline, preset.lean, preset.corner)
        return look.tidied
    }
}

/// A set of inks that go together.
public struct LookPreset: Identifiable, Sendable, Equatable {
    public let name: String
    public let accent: String, copy: String, dash: String, paper: String
    public var dots = 0.6, outline = 2.5, lean = 2.0, corner = 14.0
    public var id: String { name }

    public static let all: [LookPreset] = [
        LookPreset(name: "Original", accent: "#E87E24", copy: "#2473D8", dash: "#C9372C", paper: "#F6F3EC"),
        LookPreset(name: "Bubblegum", accent: "#FF6FA5", copy: "#7A5CFF", dash: "#FFB400", paper: "#FFF4F8", dots: 0.8, lean: 3, corner: 20),
        LookPreset(name: "Sunday Paper", accent: "#E5483A", copy: "#F2B632", dash: "#2A6FBB", paper: "#FFF8E3", dots: 1, outline: 3, lean: 2.5, corner: 6),
        LookPreset(name: "Mint Condition", accent: "#1FBF8F", copy: "#FF7A59", dash: "#6B4EE6", paper: "#F2FBF6", dots: 0.6, lean: 1.5, corner: 18),
        LookPreset(name: "Blueprint", accent: "#5BA7FF", copy: "#1F4FA8", dash: "#FFD23F", paper: "#F1F6FF", dots: 0.4, outline: 2, lean: 0, corner: 8),
        LookPreset(name: "Grape Soda", accent: "#A06BFF", copy: "#27C2C9", dash: "#FF5C8A", paper: "#F8F4FF", dots: 0.8, lean: 3, corner: 16),
        LookPreset(name: "Quiet", accent: "#C9A06A", copy: "#6F7F92", dash: "#B0614F", paper: "#F5F2EC", dots: 0, outline: 1.5, lean: 0, corner: 14)
    ]
}
