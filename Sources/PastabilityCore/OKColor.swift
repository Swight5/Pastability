import Foundation

/// A color the way eyes sort them: how light, how colorful and which hue.
public struct OKLCH: Sendable, Equatable {
    /// 0 is black, 1 is white.
    public var lightness: Double
    /// 0 is gray. Screens reach about 0.32 at most.
    public var chroma: Double
    /// 0 to 360 degrees.
    public var hue: Double

    public init(lightness: Double, chroma: Double, hue: Double) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
    }

    /// The color, with as much of its chroma as a screen can show.
    public var color: ParsedColor {
        let rgb = Self.rgb(lightness, min(chroma, Self.mostChroma(lightness: lightness, hue: hue)), hue)
        return ParsedColor(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    /// The strongest chroma a screen has for this lightness and hue.
    public static func mostChroma(lightness: Double, hue: Double) -> Double {
        var low = 0.0, high = 0.4
        for _ in 0..<24 {
            let middle = (low + high) / 2
            let rgb = rgb(lightness, middle, hue)
            let fits = [rgb.0, rgb.1, rgb.2].allSatisfy { $0 >= -0.0004 && $0 <= 1.0004 }
            if fits { low = middle } else { high = middle }
        }
        return low
    }

    private static func rgb(_ l: Double, _ c: Double, _ h: Double) -> (Double, Double, Double) {
        let a = c * cos(h * .pi / 180), b = c * sin(h * .pi / 180)
        let long = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
        let medium = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let short = pow(l - 0.0894841775 * a - 1.291485548 * b, 3)
        func gamma(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        return (
            gamma(4.0767416621 * long - 3.3077115913 * medium + 0.2309699292 * short),
            gamma(-1.2684380046 * long + 2.6097574011 * medium - 0.3413193965 * short),
            gamma(-0.0041960863 * long - 0.7034186147 * medium + 1.707614701 * short)
        )
    }
}

extension ParsedColor {
    /// "#E87E24", "e87e24" or any form the clip classifier knows.
    public init?(hex: String) {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let color = ClipClassifier.parseColor(trimmed.hasPrefix("#") || trimmed.contains("(") ? trimmed : "#" + trimmed) else { return nil }
        self = color
    }

    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    /// Lightness and the two color axes of OKLab.
    var lab: (l: Double, a: Double, b: Double) {
        let r = Self.linear(red), g = Self.linear(green), b = Self.linear(blue)
        let long = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let medium = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let short = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (
            0.2104542553 * long + 0.793617785 * medium - 0.0040720468 * short,
            1.9779984951 * long - 2.428592205 * medium + 0.4505937099 * short,
            0.0259040371 * long + 0.7827717662 * medium - 0.808675766 * short
        )
    }

    public var oklch: OKLCH {
        let lab = lab
        let chroma = (lab.a * lab.a + lab.b * lab.b).squareRoot()
        let hue = atan2(lab.b, lab.a) * 180 / .pi
        return OKLCH(lightness: lab.l, chroma: chroma, hue: chroma < 0.0005 ? 0 : (hue < 0 ? hue + 360 : hue))
    }

    public var oklchString: String {
        let value = oklch
        return String(format: "oklch(%.1f%% %.3f %.1f)", value.lightness * 100, value.chroma, value.hue)
    }

    public var luminance: Double { 0.2126 * Self.linear(red) + 0.7152 * Self.linear(green) + 0.0722 * Self.linear(blue) }

    /// How readable one color is on another, from 1 to 21. Small text needs 4.5.
    public func contrast(with other: ParsedColor) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// How different two colors look. Below 2, hardly anyone can tell them apart.
    public func difference(from other: ParsedColor) -> Double {
        let a = lab, b = other.lab
        return 100 * ((a.l - b.l) * (a.l - b.l) + (a.a - b.a) * (a.a - b.a) + (a.b - b.b) * (a.b - b.b)).squareRoot()
    }

    /// The same hue, made lighter or darker until it reads on the background.
    public func readable(on background: ParsedColor, atLeast ratio: Double = 4.5) -> ParsedColor {
        guard contrast(with: background) < ratio else { return self }
        var value = oklch
        let step = background.luminance > 0.18 ? -0.01 : 0.01
        while value.lightness > 0.02, value.lightness < 0.99 {
            value.lightness += step
            let candidate = value.color
            if candidate.contrast(with: background) >= ratio { return candidate }
        }
        return step < 0 ? ParsedColor(red: 0, green: 0, blue: 0) : ParsedColor(red: 1, green: 1, blue: 1)
    }

    /// The same color, kept between two lightness values.
    public func clamped(lightness range: ClosedRange<Double>) -> ParsedColor {
        var value = oklch
        guard !range.contains(value.lightness) else { return self }
        value.lightness = min(max(value.lightness, range.lowerBound), range.upperBound)
        return value.color
    }
}
