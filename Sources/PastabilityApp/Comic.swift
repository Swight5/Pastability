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
        let outer = min(rect.width, rect.height) / 2
        // Uneven spikes, repeated so that the outline stays balanced.
        let reach: [CGFloat] = [1, 0.86, 0.95, 0.82]
        var path = Path()
        for step in 0..<(points * 2) {
            let radius = step.isMultiple(of: 2) ? outer * reach[(step / 2) % reach.count] : outer * 0.66
            let angle = CGFloat(step) * .pi / CGFloat(points) - .pi / 2
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Pops over a card when it has been copied.
struct CopiedBurst: View {
    var size: CGFloat = 74

    var body: some View {
        ZStack {
            BurstShape().fill(Brand.cobalt).offset(x: -3, y: -2.5)
            BurstShape().stroke(Brand.ink, style: StrokeStyle(lineWidth: 5, lineJoin: .round))
            BurstShape().fill(Brand.orange)
            Image(systemName: "checkmark").font(.system(size: size * 0.29, weight: .black)).foregroundStyle(Brand.ink)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(-8))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The dash at the foot of the logo. It marks the clip that is on the clipboard right now.
struct ClipboardDash: View {
    @Environment(\.slipTone) private var tone
    var body: some View {
        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            .fill(tone.isPaper ? Brand.crimson : Color(hex: 0xE5493D))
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
            front.stroke(Brand.ink, lineWidth: 4).opacity(copyOffset > 0.01 ? 1 : 0)
            front.fill(fill ?? tone.surface)
            if !tone.isPaper { front.stroke(tone.hairline, lineWidth: 1) }
            SlipFlap(radius: radius, fold: fold, peel: peel).fill(Brand.orange)
            SlipFlap(radius: radius, fold: fold, peel: peel)
                .stroke(Brand.ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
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
            path.addArc(tangent1End: corners[index % 4], tangent2End: corners[(index + 1) % 4], radius: 11)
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
