import PastabilityCore
import SwiftUI

/// The look every view is drawn with. Views read it while they draw, so a change in Settings shows everywhere at once.
@Observable
final class Theme {
    static let shared = Theme()

    private(set) var look = ShelfLook()
    /// The folded corner and everything that asks to be pressed.
    private(set) var accent = Color(hex: 0xE87E24)
    private(set) var accentLit = Color(hex: 0xF08D36)
    /// The accent as small text or an edge on paper.
    private(set) var accentDeep = Color(hex: 0x994C0C)
    /// The accent as small text on black.
    private(set) var accentOnInk = Color(hex: 0xE87E24)
    /// Ink or paper, whichever reads on the accent.
    private(set) var onAccent = Color(hex: 0x141312)
    /// The sheet behind the front card.
    private(set) var sheet = Color(hex: 0x2473D8)
    private(set) var onSheet = Color(hex: 0xF6F3EC)
    private(set) var dash = Color(hex: 0xC9372C)
    private(set) var dashOnInk = Color(hex: 0xE5493D)
    private(set) var paper = SlipTone.paper(surface: ParsedColor(hex: "#F6F3EC")!)

    /// The logo you picked. Nothing for the original, which is the app's own icon.
    private(set) var mark: NSImage?

    init() { wear(ShelfLook(), force: true) }

    func wear(_ next: ShelfLook, force: Bool = false) {
        let next = next.tidied
        guard force || next != look else { return }
        if force || next.logo != look.logo { mark = LogoArt.image(next.logo) }
        look = next
        let accent = ParsedColor(hex: next.accentHex)!, sheet = ParsedColor(hex: next.copyHex)!, paper = ParsedColor(hex: next.paperHex)!
        let ink = ParsedColor(hex: "#141312")!, black = ParsedColor(red: 0, green: 0, blue: 0)
        func readable(on background: ParsedColor) -> Color {
            background.contrast(with: ink) >= background.contrast(with: paper) * 0.85 ? Color(ink) : Color(paper)
        }
        var lit = accent.oklch
        lit.lightness = min(lit.lightness + 0.045, 0.95)
        self.accent = Color(accent)
        accentLit = Color(lit.color)
        accentDeep = Color(accent.readable(on: paper, atLeast: 5.2))
        accentOnInk = Color(accent.readable(on: black, atLeast: 5))
        onAccent = readable(on: accent)
        self.sheet = Color(sheet)
        onSheet = readable(on: sheet)
        let dash = ParsedColor(hex: next.dashHex)!
        self.dash = Color(dash)
        dashOnInk = Color(dash.readable(on: black, atLeast: 5))
        self.paper = SlipTone.paper(surface: paper)
    }
}

enum Motion {
    /// The speed and give set in Settings, applied to every movement alike.
    private static func spring(_ response: Double, _ damping: Double) -> Animation {
        let look = Theme.shared.look
        let give = (look.bounce - 0.5) * 2
        let damped = give < 0 ? damping + (0.98 - damping) * -give : damping * (1 - 0.24 * give)
        return .spring(response: response / look.speed, dampingFraction: min(damped, 1))
    }

    /// Hover, press and small state changes.
    static var snap: Animation { spring(0.22, 0.82) }
    /// Panels, selection and layout.
    static var glide: Animation { spring(0.34, 0.86) }
    /// The folded corner. Slightly loose, like paper.
    static var peel: Animation { spring(0.32, 0.58) }
    /// The notch stretching into the shelf, with a touch of give at the end.
    static var unfold: Animation { spring(0.42, 0.78) }
    /// Cards dealt from the middle out to the sides.
    static var deal: Animation { spring(0.5, 0.76) }
    /// A sound effect landing on the page.
    static var pop: Animation { spring(0.3, 0.5) }
    /// Closing. Quicker, and it settles without a bounce.
    static var fold: Animation { .spring(response: 0.32 / Theme.shared.look.speed, dampingFraction: 0.95) }
}

// MARK: - Color

enum Brand {
    static let ink = Color(hex: 0x141312)
    static var paper: Color { Theme.shared.paper.surface }
    static var orange: Color { Theme.shared.accent }
    static var orangeDeep: Color { Theme.shared.accentDeep }
    static var orangeLit: Color { Theme.shared.accentLit }
    static var onOrange: Color { Theme.shared.onAccent }
    static var orangeOnInk: Color { Theme.shared.accentOnInk }
    static var cobalt: Color { Theme.shared.sheet }
    static var onCobalt: Color { Theme.shared.onSheet }
    static var crimson: Color { Theme.shared.dash }
    /// Ink lines around cards. Everything thinner follows from it.
    static var outline: CGFloat { Theme.shared.look.outline }
    static var corner: CGFloat { Theme.shared.look.corner }
}

extension Font {
    /// Text on cards and tabs, at the size chosen in Settings.
    static func slip(_ size: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> Font {
        .system(size: size * Theme.shared.look.textScale, weight: weight, design: design)
    }
}

extension SlipTone {
    /// The front card, in the paper chosen in Settings.
    static var paper: SlipTone { Theme.shared.paper }

    static func paper(surface: ParsedColor) -> SlipTone {
        var well = surface.oklch
        well.lightness -= 0.045
        return SlipTone(
            isPaper: true,
            surface: Color(surface),
            surfaceHover: Color(surface),
            well: Color(well.color),
            fill: Color(hex: 0x141312).opacity(0.07),
            fillHover: Color(hex: 0x141312).opacity(0.14),
            hairline: Color(hex: 0x141312).opacity(0.13),
            text: Color(hex: 0x141312),
            secondary: Color(hex: 0x5A544D),
            tertiary: Color(hex: 0x6A635B),
            link: Color(hex: 0x1B5CB0),
            danger: Color(hex: 0xB02E24),
            success: Color(hex: 0x18704A)
        )
    }
}
