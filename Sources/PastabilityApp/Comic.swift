import PastabilityCore
import SwiftUI

// The logo's own parts, reused as interface: ink outlines, a cobalt copy behind the slip,
// an orange fold, a crimson dash, flat color and no blur.

// MARK: - Print textures and shapes

/// Printed dots that grow toward the bottom-right corner, like shading in a comic.
struct Halftone: View {
    var color: Color
    var spacing: CGFloat = 8
    var largest: CGFloat = 2.6

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            var path = Path()
            var row = 0
            var y: CGFloat = 0
            while y < size.height + spacing {
                var x: CGFloat = row.isMultiple(of: 2) ? 0 : spacing / 2
                while x < size.width + spacing {
                    let progress = (x / size.width + y / size.height) / 2
                    let radius = largest * max(0, progress * 1.5 - 0.5)
                    if radius > 0.25 {
                        path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                    }
                    x += spacing
                }
                y += spacing * 0.5
                row += 1
            }
            context.fill(path, with: .color(color))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The spiky burst comics put around a sound effect.
nonisolated struct BurstShape: Shape {
    var points = 12

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        // Uneven spikes, repeated so that the outline stays balanced.
        let reach: [CGFloat] = [1, 0.86, 0.95, 0.82]
        var path = Path()
        for step in 0..<(points * 2) {
            let radius = step.isMultiple(of: 2) ? reach[(step / 2) % reach.count] : 0.66
            let angle = CGFloat(step) * .pi / CGFloat(points) - .pi / 2
            let point = CGPoint(x: center.x + cos(angle) * radius * rect.width / 2, y: center.y + sin(angle) * radius * rect.height / 2)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Pops over a card when it has been copied: a sound effect, or a check mark for a quiet shelf.
struct CopiedBurst: View {
    var size: CGFloat = 74
    /// Picks the word, so it stays the same while it shows.
    var seed: Int?

    private static let words = ["SNAG!", "YOINK!", "GOT IT!", "SNIP!", "MINE!", "KA-CHING!"]

    var body: some View {
        let word = seed.map { Self.words[abs($0) % Self.words.count] }
        let shape = BurstShape(points: word == nil ? 12 : 14)
        ZStack {
            shape.fill(Brand.cobalt).offset(x: -4, y: -3)
            shape.stroke(Brand.ink, style: StrokeStyle(lineWidth: 5, lineJoin: .round))
            shape.fill(Brand.orange)
            Halftone(color: Brand.paper.opacity(0.5), spacing: 7, largest: 2.4).clipShape(shape)
            if let word {
                ComicWord(text: word, size: size * (word.count > 7 ? 0.21 : 0.27))
            } else {
                Image(systemName: "checkmark").font(.system(size: size * 0.29, weight: .black)).foregroundStyle(Brand.onOrange)
            }
        }
        .frame(width: word == nil ? size : size * 1.72, height: size * (word == nil ? 1 : 1.12))
        .rotationEffect(.degrees(-8))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Hand lettering for sound effects: slanted, heavy and ringed with ink.
struct ComicWord: View {
    let text: String
    var size: CGFloat = 22
    var color: Color?

    var body: some View {
        let letters = Text(text).font(.system(size: size, weight: .black, design: .rounded)).fixedSize()
        ZStack {
            ForEach(0..<8, id: \.self) { step in
                letters.foregroundStyle(Brand.ink)
                    .offset(x: cos(Double(step) * .pi / 4) * size * 0.085, y: sin(Double(step) * .pi / 4) * size * 0.085)
            }
            letters.foregroundStyle(color ?? Brand.paper)
        }
        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.16, d: 1, tx: size * 0.08, ty: 0))
        .accessibilityHidden(true)
    }
}

/// Lines that rush out from the middle, as when something bursts open.
nonisolated struct ActionLines: Shape {
    /// 0 to 1: from the middle out past the edges.
    var progress: CGFloat
    var count = 34

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard progress > 0.001, progress < 0.999 else { return path }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        for line in 0..<count {
            // Uneven spacing, the same every time.
            let wobble = CGFloat((line * 37) % 19) / 19
            let angle = (CGFloat(line) + wobble * 0.7) / CGFloat(count) * 2 * .pi
            let start = (0.3 + wobble * 0.12) * (0.55 + progress), end = min(start + 0.55 * (1 - progress) + 0.05, 1.5)
            let width = (0.008 + 0.012 * wobble) * (1 - progress)
            func point(_ reach: CGFloat, _ turn: CGFloat) -> CGPoint {
                CGPoint(x: center.x + cos(angle + turn) * reach * rect.width * 0.62, y: center.y + sin(angle + turn) * reach * rect.height * 0.95)
            }
            path.move(to: point(start, 0))
            path.addLine(to: point(end, -width))
            path.addLine(to: point(end, width))
            path.closeSubpath()
        }
        return path
    }
}

private final class LineBurst: ObservableObject { @Published var progress: CGFloat = 0 }

/// Plays the action lines once when it appears.
struct ActionBurst: View {
    let color: Color
    @StateObject private var burst = LineBurst()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ActionLines(progress: burst.progress)
            .fill(color)
            .opacity(Double(1 - burst.progress) * 0.9)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion, Theme.shared.look.bursts else { return }
                withAnimation(.easeOut(duration: 0.55 / Theme.shared.look.speed)) { burst.progress = 1 }
            }
    }
}

/// Comic dots rising from the foot of the shelf, in the color of the open gallery.
struct ShelfPrint: View {
    let color: Color
    let strength: Double

    var body: some View {
        Canvas { context, size in
            guard strength > 0.01, size.width > 0, size.height > 60 else { return }
            let spacing: CGFloat = 9
            var path = Path()
            var y = size.height + 2, row = 0
            while y > 40 {
                let rise = (size.height - y) / (size.height - 40)
                var x: CGFloat = row.isMultiple(of: 2) ? 0 : spacing / 2
                while x < size.width + spacing {
                    // Heavier in the corners, so the card in the middle keeps its room.
                    let side = abs(x / size.width - 0.5) * 2
                    let radius = 3.9 * (0.2 + 0.8 * side * side) * max(0, 1 - rise * 1.5) * strength
                    if radius > 0.3 { path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)) }
                    x += spacing
                }
                y -= spacing / 2
                row += 1
            }
            context.fill(path, with: .color(color.opacity(0.62)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The dash at the foot of the logo. It marks the clip that is on the clipboard right now.
struct ClipboardDash: View {
    @Environment(\.slipTone) private var tone
    var body: some View {
        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            .fill(tone.isPaper ? Brand.crimson : Theme.shared.dashOnInk)
            .frame(width: 13, height: 6)
            .overlay { if tone.isPaper { RoundedRectangle(cornerRadius: 2.5, style: .continuous).stroke(Brand.ink, lineWidth: 1.5) } }
            .accessibilityHidden(true)
    }
}

/// The slip from the logo: paper or ink in front, a cobalt copy sliding out behind it, an orange fold when pinned.
struct SlipBackground: View {
    let tone: SlipTone
    var fill: Color?
    let radius: CGFloat
    let fold: CGFloat
    let peel: CGFloat
    /// 0 hides the cobalt copy behind the slip; 1 slides it all the way out.
    let copyOffset: CGFloat

    var body: some View {
        let front = SlipShape(radius: radius, fold: fold, peel: peel)
        ZStack {
            front.fill(Brand.cobalt)
                .offset(x: -4 * copyOffset, y: -4 * copyOffset)
                .opacity(copyOffset > 0.01 ? 1 : 0)
            front.stroke(Brand.ink, lineWidth: Brand.outline * 1.6).opacity(copyOffset > 0.01 ? 1 : 0)
            front.fill(fill ?? tone.surface)
            if !tone.isPaper { front.stroke(tone.hairline, lineWidth: 1) }
            SlipFlap(radius: radius, fold: fold, peel: peel).fill(Brand.orange)
            SlipFlap(radius: radius, fold: fold, peel: peel)
                .stroke(Brand.ink, style: StrokeStyle(lineWidth: Brand.outline * 0.8, lineJoin: .round))
        }
    }
}

// MARK: - The shelf's outline

/// Hangs from the top edge of the screen like the notch: concave shoulders above, round corners below.
/// Every part animates, so the notch itself seems to stretch into the shelf.
nonisolated struct ShelfShape: Shape {
    var minX: CGFloat
    var width: CGFloat
    var height: CGFloat
    var shoulder: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>> {
        get { .init(.init(minX, width), .init(height, .init(shoulder, radius))) }
        set {
            minX = newValue.first.first
            width = newValue.first.second
            height = newValue.second.first
            shoulder = newValue.second.second.first
            radius = newValue.second.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let left = rect.minX + minX, right = left + max(width, 0)
        let top = rect.minY, bottom = top + max(height, 0)
        let r = max(0, min(radius, width / 2, height / 2))
        let s = max(0, min(shoulder, height - r))
        var path = Path()
        path.move(to: CGPoint(x: left - s, y: top))
        path.addQuadCurve(to: CGPoint(x: left, y: top + s), control: CGPoint(x: left, y: top))
        path.addLine(to: CGPoint(x: left, y: bottom - r))
        path.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left + r, y: bottom), radius: r)
        path.addLine(to: CGPoint(x: right - r, y: bottom))
        path.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: bottom - r), radius: r)
        path.addLine(to: CGPoint(x: right, y: top + s))
        path.addQuadCurve(to: CGPoint(x: right + s, y: top), control: CGPoint(x: right, y: top))
        path.closeSubpath()
        return path
    }
}

/// A comic panel. Neighbors share a slanted gutter.
nonisolated struct ComicPanel: Shape {
    var slantsLeft: Bool
    var slantsRight: Bool
    var slant: CGFloat = 18
    var radius: CGFloat = 11

    func path(in rect: CGRect) -> Path {
        let corners = [
            CGPoint(x: rect.minX + (slantsLeft ? slant : 0), y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX - (slantsRight ? slant : 0), y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY)
        ]
        var path = Path()
        path.move(to: CGPoint(x: (corners[0].x + corners[1].x) / 2, y: rect.minY))
        for index in 1...4 {
            path.addArc(tangent1End: corners[index % 4], tangent2End: corners[(index + 1) % 4], radius: radius)
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Motion

private struct SoftFocus: ViewModifier {
    let amount: CGFloat
    func body(content: Content) -> some View {
        content.blur(radius: 9 * amount).opacity(1 - amount).scaleEffect(1 - 0.05 * amount, anchor: .top)
    }
}

extension AnyTransition {
    /// Content sharpens into place while the shelf grows around it.
    static let softFocus = AnyTransition.modifier(active: SoftFocus(amount: 1), identity: SoftFocus(amount: 0))
}

extension ParsedColor {
    /// Ink or paper, whichever reads better on this color.
    var readableTone: SlipTone {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return (luminance + 0.05) / 0.056 > 0.95 / (luminance + 0.05) ? .paper : .ink
    }
}
