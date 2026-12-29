import Foundation

/// How a color is written when you copy it.
public enum ColorFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case hex, rgb, hsl, oklch
    /// For a chat with an AI agent: the exact color in every common form, and the text color that reads on it.
    case agent

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .hex: "Hex"
        case .rgb: "RGB"
        case .hsl: "HSL"
        case .oklch: "OKLCH"
        case .agent: "For AI"
        }
    }

    public func text(for color: ParsedColor) -> String {
        switch self {
        case .hex: color.hexString
        case .rgb: color.rgbString
        case .hsl: color.hslString
        case .oklch: color.oklchString
        case .agent: Self.brief(color)
        }
    }

    /// One line, so it also fits in the middle of a sentence: "Make the button #E87E24 (exactly this color: …)".
    private static func brief(_ color: ParsedColor) -> String {
        let black = ParsedColor(red: 0, green: 0, blue: 0), white = ParsedColor(red: 1, green: 1, blue: 1)
        let ink = color.contrast(with: black) >= color.contrast(with: white) ? black : white
        let contrast = String(format: "%.1f", color.contrast(with: ink))
        return "\(color.hexString) (exactly this color: \(color.rgbString), \(color.hslString), \(color.oklchString); text on it in \(ink.hexString), contrast \(contrast):1)"
    }
}
