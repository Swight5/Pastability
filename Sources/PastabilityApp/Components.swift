import Combine
import SwiftUI

/// Hover state for one control. `@State` is a macro whose plugin ships only with Xcode,
/// and this project builds with just the Command Line Tools.
final class HoverState: ObservableObject {
    @Published var isOn: Bool

    #if DEBUG
    /// Lets snapshots show hover states without a pointer.
    static var startsOn = false
    init() { isOn = Self.startsOn }
    #else
    init() { isOn = false }
    #endif
}

final class TapCount: ObservableObject {
    @Published var value = 0
}

// MARK: - Buttons

/// Pastability's text button.
/// - `primary` peels its corner on hover, like the slip in the logo. One per group of controls.
/// - `secondary` and `danger` fill in and lift.
struct SlipButtonStyle: ButtonStyle {
    enum Role { case primary, secondary, danger }
    enum Size { case small, regular, large }

    var role: Role = .secondary
    var size: Size = .regular
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        SlipButtonBody(configuration: configuration, role: role, size: size, fillsWidth: fillsWidth)
    }
}

extension ButtonStyle where Self == SlipButtonStyle {
    static func slip(
        _ role: SlipButtonStyle.Role = .secondary,
        size: SlipButtonStyle.Size = .regular,
        fillsWidth: Bool = false
    ) -> SlipButtonStyle {
        SlipButtonStyle(role: role, size: size, fillsWidth: fillsWidth)
    }
}

private struct SlipButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let role: SlipButtonStyle.Role
    let size: SlipButtonStyle.Size
    let fillsWidth: Bool

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isLit: Bool { hover.isOn && isEnabled }
    private var isPressed: Bool { configuration.isPressed }
    private var slab: CGFloat { size == .large ? 3 : 2 }

    private var metrics: (height: CGFloat, padding: CGFloat, font: CGFloat, radius: CGFloat, fold: CGFloat) {
        switch size {
        case .small: (24, 9, 11.5, 7, 8)
        case .regular: (28, 12, 12.5, 8, 10)
        case .large: (36, 18, 13.5, 10, 13)
        }
    }

    private var background: Color {
        switch role {
        case .primary: isLit ? Brand.orangeLit : Brand.orange
        case .secondary: isLit ? tone.fillHover : tone.fill
        case .danger: isLit ? Brand.crimson : tone.fill
        }
    }

    private var foreground: Color {
        switch role {
        case .primary: Brand.onOrange
        case .secondary: tone.text
        case .danger: isLit ? .white : tone.danger
        }
    }

    var body: some View {
        let peel: CGFloat = role == .primary && isLit && !isPressed ? 1 : 0
        configuration.label
            .font(.system(size: metrics.font, weight: role == .primary ? .heavy : .bold))
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, metrics.padding)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(height: metrics.height)
            .background {
                ZStack {
                    if role == .primary {
                        // The solid edge under the button, like the logo's hard shadow. Pressing pushes the button into it.
                        RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
                            .fill(tone.isPaper ? Brand.ink : Brand.orangeDeep)
                            .offset(y: isPressed ? 0 : slab + (isLit ? 1 : 0))
                    }
                    SlipShape(radius: metrics.radius, fold: metrics.fold, peel: peel).fill(background)
                    SlipFlap(radius: metrics.radius, fold: metrics.fold, peel: peel).fill(Brand.paper)
                    SlipFlap(radius: metrics.radius, fold: metrics.fold, peel: peel)
                        .stroke(Brand.ink, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: metrics.radius))
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(isPressed && !reduceMotion && role != .primary ? 0.95 : 1)
            .offset(y: reduceMotion ? 0 : (isPressed && role == .primary ? slab : (isLit && !isPressed ? -1 : 0)))
            .animation(reduceMotion ? nil : Motion.peel, value: peel)
            .animation(reduceMotion ? nil : Motion.snap, value: isLit)
            .animation(reduceMotion ? nil : Motion.snap, value: isPressed)
            .onHover { hover.isOn = $0 }
    }
}

/// Plain content that dips when pressed. For rows, chips and other custom-drawn controls.
struct DipButtonStyle: ButtonStyle {
    var depth: CGFloat = 0.96
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? depth : 1)
            .animation(reduceMotion ? nil : Motion.snap, value: configuration.isPressed)
    }
}

/// Icon-only button. Its background blooms on hover and the symbol bounces when used.
struct SlipIconButton: View {
    let symbol: String
    let label: String
    var shortcut: String?
    var isOn = false
    var isDanger = false
    var size: CGFloat = 28
    let action: () -> Void

    @StateObject private var taps = TapCount()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            if !reduceMotion { taps.value += 1 }
            action()
        } label: {
            SlipIcon(symbol: symbol, isOn: isOn, isDanger: isDanger, size: size)
                .symbolEffect(.bounce, value: taps.value)
        }
        .buttonStyle(DipButtonStyle(depth: 0.86))
        .help(shortcut.map { "\(label) (\($0))" } ?? label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The look of an icon button, also used as the label of icon-only menus.
struct SlipIcon: View {
    let symbol: String
    var isOn = false
    var isDanger = false
    var size: CGFloat = 28
    /// Fills the symbol with its color instead of tinting it, for places that would tint it themselves.
    var isPainted = false

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isLit = hover.isOn && isEnabled
        let color = isOn ? tone.surface : (isLit ? (isDanger ? tone.danger : tone.text) : tone.secondary)
        let image = Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .medium))
            .contentTransition(.symbolEffect(.replace))
        Group {
            if isPainted { color.mask { image } } else { image.foregroundStyle(color) }
        }
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                    .fill(isOn ? tone.text : tone.fillHover)
                    .scaleEffect(isLit || isOn || reduceMotion ? 1 : 0.6)
                    .opacity(isLit || isOn ? 1 : 0)
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.4)
            .animation(reduceMotion ? nil : Motion.snap, value: isLit)
            .animation(reduceMotion ? nil : Motion.snap, value: isOn)
            .onHover { hover.isOn = $0 }
    }
}

/// "Copy" that turns into a check mark once the clip is on the clipboard.
struct CopyButton: View {
    let isCopied: Bool
    var size: SlipButtonStyle.Size = .regular
    var fillsWidth = false
    let action: () -> Void

    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: isCopied ? "checkmark" : "square.on.square")
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(isCopied ? tone.success : tone.text)
                // Both words reserve space, so the button keeps its width.
                ZStack {
                    Text("Copied").opacity(isCopied ? 1 : 0)
                    Text("Copy").opacity(isCopied ? 0 : 1)
                }
            }
            .animation(reduceMotion ? nil : Motion.snap, value: isCopied)
        }
        .buttonStyle(.slip(.secondary, size: size, fillsWidth: fillsWidth))
        .accessibilityLabel(isCopied ? "Copied" : "Copy")
        .help("Copy (⌘C)")
    }
}

// MARK: - Choosing between things

/// Segmented control with a paper thumb that slides between segments.
struct SlipSegments<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
        let symbol: String
    }

    let options: [Option]
    @Binding var selection: Value
    var iconsOnly = false

    @Namespace private var namespace
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(reduceMotion ? nil : Motion.glide) { selection = option.value }
                } label: {
                    Group {
                        if iconsOnly {
                            Image(systemName: option.symbol).frame(width: 30)
                        } else {
                            Text(option.title).padding(.horizontal, 12)
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSelected ? Brand.ink : tone.secondary)
                    .frame(height: 24)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Brand.paper)
                                .matchedGeometryEffect(id: "thumb", in: namespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(DipButtonStyle())
                .help(option.title)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(tone.fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Icon filter that opens to show its name while it is on.
struct FilterChip: View {
    let symbol: String
    let title: String
    let isOn: Bool
    let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.glide) { action() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 11.5, weight: .medium))
                if isOn {
                    Text(title)
                        .font(.system(size: 11.5, weight: .medium))
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .foregroundStyle(isOn ? Brand.ink : (hover.isOn ? tone.text : tone.secondary))
            .padding(.horizontal, isOn ? 10 : 0)
            .frame(minWidth: 30)
            .frame(height: 26)
            .background(isOn ? Brand.paper : (hover.isOn ? tone.fillHover : tone.fill), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(DipButtonStyle(depth: 0.92))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Small pieces

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var onSubmit: () -> Void
    var height: CGFloat = 32

    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(focus.wrappedValue ? tone.text : tone.tertiary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(tone.tertiary))
                .textFieldStyle(.plain)
                .font(.system(size: height < 30 ? 12.5 : 13, weight: .medium))
                .foregroundStyle(tone.text)
                .focused(focus)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                SlipIconButton(symbol: "xmark.circle.fill", label: "Clear Search", size: 22) { text = "" }
                    .transition(.opacity)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .frame(height: height)
        .background(tone.fill, in: RoundedRectangle(cornerRadius: height * 0.36, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: height * 0.36, style: .continuous)
                .strokeBorder(focus.wrappedValue ? Brand.orange : tone.hairline, lineWidth: focus.wrappedValue ? 1.5 : 1)
        }
        .animation(reduceMotion ? nil : Motion.snap, value: focus.wrappedValue)
        .animation(reduceMotion ? nil : Motion.snap, value: text.isEmpty)
    }
}

struct Keycap: View {
    let keys: String
    let label: String
    @Environment(\.slipTone) private var tone

    var body: some View {
        HStack(spacing: 5) {
            Text(keys)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(tone.secondary)
                .padding(.horizontal, 5)
                .frame(height: 18)
                .background(tone.fill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(tone.tertiary)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

struct Hairline: View {
    @Environment(\.slipTone) private var tone
    var body: some View {
        Rectangle().fill(tone.hairline).frame(height: 1).accessibilityHidden(true)
    }
}

struct AppMark: View {
    var size: CGFloat = 28
    var body: some View {
        Image(nsImage: Theme.shared.mark ?? NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Text input surface shared by every small form.
struct FieldBox: ViewModifier {
    @Environment(\.slipTone) private var tone
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .scrollContentBackground(.hidden)
            .font(.system(size: 12.5))
            .foregroundStyle(tone.text)
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(tone.well, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(tone.hairline))
    }
}

extension View {
    func fieldBox() -> some View { modifier(FieldBox()) }
}
