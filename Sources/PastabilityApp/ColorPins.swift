import AppKit
import PastabilityCore
import SwiftUI

/// The color the strip under the wall describes: one from the wall, or one you saved.
struct PickedColor: Equatable {
    var serial: String
    var name: String
    var color: ParsedColor
    /// Set for a color you saved with an older version.
    var pin: ColorPin?
    /// The color itself isn't on the wall. The serial and the name are its closest neighbor's.
    var isBetween = false
}

// MARK: - What you can do with colors

extension PastabilityController {
    var pickedColor: PickedColor? {
        switch wall.side {
        case .mine:
            colors.pins.first { $0.id == wall.selectedPin }.map { PickedColor(serial: $0.serial, name: $0.name, color: $0.color, pin: $0) }
        case .wall, .copied:
            wall.selected.flatMap(ColorAtlas.color).map {
                let color = wall.exact ?? $0.color
                return PickedColor(serial: $0.serial, name: $0.name, color: color, isBetween: color.hexString != $0.hexString)
            }
        }
    }

    /// Copies a color on the wall, the way you chose unless a format is given.
    func copyColor(at number: Int, as format: ColorFormat? = nil) {
        guard let color = ColorAtlas.color(number) else { return }
        wall.selected = number
        copyColor(color.color, as: format)
    }

    func copyColor(_ color: ParsedColor, as format: ColorFormat? = nil) {
        copyColor((format ?? settings.colorFormat).text(for: color), of: color)
    }

    func copySerial(_ serial: String) {
        copyOnlyString(serial, label: "\(serial) copied")
        wall.noteCopy(serial)
    }

    /// Arrow keys move over the wall, or through the colors you saved.
    func stepColor(columns: Int = 0, rows: Int = 0) {
        guard wall.side == .mine else { return wall.step(columns: columns, rows: rows) }
        let pins = colors.matching(searchQuery)
        guard !pins.isEmpty else { return }
        let index = pins.firstIndex { $0.id == wall.selectedPin } ?? -1
        wall.selectedPin = pins[min(max(index + columns + rows * 5, 0), pins.count - 1)].id
    }

    /// Copies what is picked. Used by ⌘C, and by ⇧⌘C for an AI agent.
    func copyPickedColor(as format: ColorFormat? = nil) {
        guard let picked = pickedColor else { return }
        copyColor(picked.color, as: format)
    }

    // MARK: Mixing and saved colors

    func open(_ draft: ColorDraft, on surface: Surface) {
        wall.draftSurface = surface
        wall.draft = draft
    }

    func mixColor(on surface: Surface) {
        let start = pickedColor?.color ?? ParsedColor(hex: settings.look.accentHex)!
        open(ColorDraft(number: colors.nextNumber, color: start, origin: .mixed), on: surface)
    }

    /// Copies the mixed color and goes back to the wall, where its closest neighbor is picked.
    func copyDraft(as format: ColorFormat? = nil) {
        guard let draft = wall.draft, draft.isCodeValid else { return }
        copyColor(draft.color, as: format)
        wall.draft = nil
        wall.show(draft.color)
    }

    /// Keeps the changes to a color you saved with an older version.
    func saveDraft() {
        guard let draft = wall.draft, let id = draft.editing, var pin = colors.pins.first(where: { $0.id == id }) else { return }
        let typed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = typed.isEmpty ? ColorPin.suggestedName(for: draft.color) : typed
        let note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        (pin.hex, pin.name, pin.note) = (draft.color.hexString, name, note)
        colors.update(pin)
        wall.selectedPin = id
        setCompleted("\(pin.serial) changed", symbol: "paintpalette.fill")
        persistColors()
        wall.draft = nil
        wall.side = .mine
        searchQuery = ""
    }

    func deletePin(_ pin: ColorPin) {
        guard let index = colors.pins.firstIndex(where: { $0.id == pin.id }) else { return }
        colors.remove(pin.id)
        persistColors()
        if wall.selectedPin == pin.id { wall.selectedPin = nil }
        if colors.pins.isEmpty { wall.side = .wall }
        offerUndo(UndoSnapshot(label: "\(pin.serial) deleted", restoredPin: (pin, index)))
    }

    /// Opens the system's magnifier and copies the color under it.
    func pickColorFromScreen(on surface: Surface? = nil) {
        guard !isPickingColor else { return }
        isPickingColor = true
        rememberFrontmostAppIfExternal()
        let source = externalAppName
        let wasOpen = islandIsExpanded
        if surface == .island, !islandPinnedOpen { onCollapseIsland?() }
        NSColorSampler().show { picked in
            MainActor.assumeIsolated {
                self.isPickingColor = false
                guard let color = picked?.usingColorSpace(.sRGB) else {
                    if surface == .island, wasOpen { self.reopenColors() }
                    return
                }
                self.takeFromScreen(ParsedColor(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent), source: source, on: surface)
            }
        }
    }

    /// Copies a color from the screen. Picked from the gallery, it also shows where it would be on the wall.
    func takeFromScreen(_ color: ParsedColor, source: String?, on surface: Surface?) {
        copyColor(settings.colorFormat.text(for: color), of: color, from: source)
        if let surface {
            if surface == .island { reopenColors() }
            wall.show(color)
        } else {
            toastHUD.show(message: "\(color.hexString) copied", symbol: "eyedropper", color: Color(color))
        }
    }

    private func reopenColors() {
        onExpandIsland?(true)
        gallery = .kind(.color)
    }
}

// MARK: - The Colors gallery

/// The wall, the colors you copied, and any you saved with an older version, with one toolbar for all of them.
struct ColorGallery<Copied: View>: View {
    @Bindable var controller: PastabilityController
    let surface: Surface
    @ViewBuilder let copied: Copied

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var wall: ColorWallModel { controller.wall }
    private var anim: Animation? { reduceMotion ? nil : Motion.glide }

    var body: some View {
        VStack(spacing: 8) {
            toolbar.frame(height: 28)
            switch wall.side {
            case .wall:
                ColorWallSurface(controller: controller, surface: surface).padding(.leading, -8)
                strip
            case .mine:
                MyColors(controller: controller, surface: surface)
                if controller.pickedColor != nil { strip }
            case .copied:
                copied
            }
        }
    }

    private var strip: some View {
        ColorStrip(controller: controller, surface: surface).frame(height: 58)
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            SlipSegments(
                options: [
                    .init(value: .wall, title: "Wall", symbol: "square.grid.3x3.fill"),
                    .init(value: .copied, title: "Copied", symbol: "doc.on.doc")
                ] + (controller.colors.pins.isEmpty ? [] : [.init(value: .mine, title: "Saved \(controller.colors.pins.count)", symbol: "tray.full")]),
                selection: Binding(get: { wall.side }, set: { wall.side = $0 })
            )
            Spacer(minLength: 8)
            FormatMenu(controller: controller)
            StickerButton(doodle: .dropper, title: "From Screen") { controller.pickColorFromScreen(on: surface) }
                .help(controller.tip("Pick up any color you can see", .pickColor))
            StickerButton(doodle: .brush, title: "Mix") { withAnimation(anim) { controller.mixColor(on: surface) } }
                .help("Create a new color")
            if wall.side == .wall {
                HStack(spacing: 0) {
                    SlipIconButton(symbol: "minus.magnifyingglass", label: "Zoom Out", shortcut: "⌘−", size: 27) { withAnimation(anim) { wall.zoom(by: 0.55) } }
                        .disabled(!wall.canZoomOut)
                    SlipIconButton(symbol: "plus.magnifyingglass", label: "Zoom In", shortcut: "⌘+", size: 27) { withAnimation(anim) { zoomIn() } }
                        .disabled(!wall.canZoomIn)
                }
                .padding(.leading, 4)
            }
        }
    }

    private func zoomIn() {
        if wall.zoom < 1.05, let selected = wall.selected { wall.fly(to: selected) } else { wall.zoom(by: 1.8) }
    }
}

/// What a click on the wall copies.
private struct FormatMenu: View {
    @Bindable var controller: PastabilityController
    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Menu {
            Picker("A click copies", selection: $controller.settings.colorFormat) {
                ForEach(ColorFormat.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Text("Copies \(controller.settings.colorFormat.title)").font(.system(size: 12, weight: .bold)).fixedSize()
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .heavy))
            }
            .foregroundStyle(hover.isOn ? tone.text : tone.secondary)
            .padding(.horizontal, 9)
            .frame(height: 27)
            .background(hover.isOn ? tone.fillHover : tone.fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(DipButtonStyle(depth: 0.93))
        .menuIndicator(.hidden)
        .fixedSize()
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .help("What a click on a color copies")
        .accessibilityLabel("A click copies \(controller.settings.colorFormat.title)")
    }
}

/// A sticker and a word on a button.
struct StickerButton: View {
    let doodle: Doodle
    let title: String
    var isOn = false
    let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                PerkyDoodle(doodle: doodle, size: 20, edge: !isOn && !tone.isPaper, isOn: isOn, isHovered: hover.isOn)
                Text(title).font(.system(size: 12, weight: .bold)).fixedSize()
            }
            .foregroundStyle(isOn ? Brand.onOrange : (hover.isOn ? tone.text : tone.secondary))
            .padding(.leading, 5)
            .padding(.trailing, 9)
            .frame(height: 27)
            .background(isOn ? Brand.orange : (hover.isOn ? tone.fillHover : tone.fill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.93))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .animation(reduceMotion ? nil : Motion.snap, value: isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Everything about one color

private struct ColorStrip: View {
    let controller: PastabilityController
    let surface: Surface
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            if let picked = controller.pickedColor {
                details(picked).transition(.opacity)
            } else {
                DoodleView(doodle: .palette, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hint.title).font(.system(size: 13, weight: .heavy)).foregroundStyle(tone.text)
                    Text(hint.detail).font(.system(size: 12)).foregroundStyle(tone.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .frame(maxHeight: .infinity)
        .background(tone.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(reduceMotion ? nil : Motion.snap, value: controller.pickedColor == nil)
    }

    private var hint: (title: String, detail: String) {
        guard let found = controller.wall.matches else {
            return ("\(ColorAtlas.count.formatted()) colors, each with its own number", "Click one and it’s copied. Pinch or scroll to come closer.")
        }
        if found.isEmpty { return ("Nothing on the wall matches", "Try a word like teal or dusty, a number like PB-0427, or a code like #E87E24.") }
        return ("\(found.count.formatted()) colors match", "Click one and it’s copied.")
    }

    @ViewBuilder
    private func details(_ picked: PickedColor) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2)).offset(x: -3, y: -3)
            shape.fill(Color(picked.color)).overlay(shape.stroke(Brand.ink, lineWidth: 2))
        }
        .frame(width: 40, height: 38)
        .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Text(picked.name).font(.system(size: 13, weight: .heavy)).foregroundStyle(tone.text)
                    .frame(maxWidth: surface == .studio ? 300 : 170, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                value(picked.serial, label: "serial number", isSerial: true) { controller.copySerial(picked.serial) }
                if let note = about(picked) { Text(note).font(.system(size: 11.5)).foregroundStyle(tone.tertiary) }
            }
            // All of them where there is room. A code that is cut off helps nobody.
            ViewThatFits(in: .horizontal) {
                codes([.hex, .rgb, .hsl, .oklch], of: picked.color)
                codes([.hex, .rgb, .oklch], of: picked.color)
                codes([.hex, .rgb], of: picked.color)
            }
        }
        .lineLimit(1)
        Spacer(minLength: 0)
        if surface == .studio { ReadableOn(color: picked.color) }
        if let pin = picked.pin {
            SlipIconButton(symbol: "pencil", label: "Change", size: 30) {
                withAnimation(reduceMotion ? nil : Motion.glide) { controller.open(ColorDraft(changing: pin), on: surface) }
            }
            SlipIconButton(symbol: "trash", label: "Delete", isDanger: true, size: 30) {
                withAnimation(reduceMotion ? nil : Motion.glide) { controller.deletePin(pin) }
            }
        }
        let isCopied = controller.wall.justCopied == ColorFormat.agent.text(for: picked.color)
        Button(isCopied ? "Copied" : "Copy for AI") { controller.copyColor(picked.color, as: .agent) }
            .buttonStyle(.slip(.primary))
            .help("One line that tells an AI agent the exact color (⇧⌘C)")
    }

    private func codes(_ formats: [ColorFormat], of color: ParsedColor) -> some View {
        HStack(spacing: 4) {
            ForEach(formats) { format in
                value(format.text(for: color), label: "\(format.title) code") { controller.copyColor(color, as: format) }
            }
        }
        .fixedSize()
    }

    private func about(_ picked: PickedColor) -> String? {
        guard let pin = picked.pin else { return picked.isBetween ? "is the closest on the wall" : nil }
        if !pin.note.isEmpty { return pin.note }
        let day = pin.createdAt.formatted(date: .abbreviated, time: .omitted)
        return pin.sourceAppName.map { "From \($0), \(day)" } ?? day
    }

    private func value(_ text: String, label: String, isSerial: Bool = false, copy: @escaping () -> Void) -> some View {
        CodeChip(text: text, label: label, isSerial: isSerial, isCopied: controller.wall.justCopied == text, action: copy)
    }
}

/// A code you can click to copy.
private struct CodeChip: View {
    let text: String
    let label: String
    let isSerial: Bool
    let isCopied: Bool
    let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Text(text).opacity(isCopied ? 0 : 1)
                .overlay { if isCopied { Text("Copied").fixedSize() } }
                .font(.system(size: 11, weight: isSerial ? .heavy : .semibold))
                .monospacedDigit()
                .foregroundStyle(isCopied || isSerial ? Brand.ink : (hover.isOn ? tone.text : tone.secondary))
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(isCopied ? Brand.orange : (isSerial ? Brand.paper : (hover.isOn ? tone.fillHover : tone.fill)), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.92))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .animation(reduceMotion ? nil : Motion.snap, value: isCopied)
        .onHover { hover.isOn = $0 }
        .help("Copy the \(label)")
        .accessibilityLabel("Copy \(text)")
    }
}

/// How well text in this color reads on white and on black. 4.5 is enough for small text.
private struct ReadableOn: View {
    let color: ParsedColor
    var body: some View {
        HStack(spacing: 4) {
            sample(on: ParsedColor(red: 1, green: 1, blue: 1), word: "white")
            sample(on: ParsedColor(red: 0, green: 0, blue: 0), word: "black")
        }
    }

    private func sample(on back: ParsedColor, word: String) -> some View {
        let ratio = color.contrast(with: back)
        return VStack(spacing: 0) {
            Text("Aa").font(.system(size: 14, weight: .heavy)).foregroundStyle(Color(color))
            Text(String(format: "%.1f", ratio)).font(.system(size: 9.5, weight: .bold)).foregroundStyle(back.luminance > 0.5 ? Color.black.opacity(0.62) : Color.white.opacity(0.62))
        }
        .frame(width: 38, height: 38)
        .background(Color(back), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.14)))
        .help(ratio >= 4.5 ? "Small text reads well on \(word)" : (ratio >= 3 ? "Only large text reads on \(word)" : "Too close to \(word) for text"))
        .accessibilityLabel("Contrast on \(word): \(String(format: "%.1f", ratio))")
    }
}

// MARK: - Colors saved with an older version

private struct MyColors: View {
    let controller: PastabilityController
    let surface: Surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pins = controller.colors.matching(controller.searchQuery)
        if pins.isEmpty {
            VStack(spacing: 10) {
                EmptyNote(doodle: .palette, title: "No saved color matches", message: "Search for a name, a note, a code or a number like MY-0001.") { EmptyView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 122, maximum: 170), spacing: 12)], spacing: 14) {
                        ForEach(pins) { pin in
                            PinCard(pin: pin, controller: controller, surface: surface)
                                .transition(.scale(scale: 0.5).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 14)
                    .padding(.bottom, 10)
                }
                .scrollIndicators(.never)
                .onChange(of: controller.wall.selectedPin) { _, id in
                    if let id { withAnimation(reduceMotion ? nil : Motion.glide) { proxy.scrollTo(id) } }
                }
            }
        }
    }
}

/// A paint chip.
private struct PinCard: View {
    let pin: ColorPin
    let controller: PastabilityController
    let surface: Surface

    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isOn = controller.wall.selectedPin == pin.id
        let isCopied = isOn && controller.wall.justCopied != nil
        let radius = min(Brand.corner, 14)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(spacing: 0) {
            Color(pin.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(pin.name).font(.system(size: 12, weight: .heavy)).foregroundStyle(Brand.ink)
                HStack {
                    Text(pin.serial)
                    Spacer(minLength: 2)
                    Text(pin.color.hexString)
                }
                .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(SlipTone.paper.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .background(Brand.paper)
        }
        .frame(height: 104)
        .clipShape(shape)
        .overlay(shape.stroke(Brand.ink, lineWidth: 2))
        .background {
            shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2)).offset(x: isOn ? -5 : 0, y: isOn ? -5 : 0)
        }
        .overlay {
            if isCopied { CopiedBurst(size: 58, seed: Theme.shared.look.bursts ? pin.number : nil).transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity)) }
        }
        .rotationEffect(.degrees(reduceMotion ? 0 : (hover.isOn ? 0 : Double(pin.number % 3 - 1) * Theme.shared.look.lean * 0.4)))
        .offset(y: hover.isOn && !reduceMotion ? -3 : 0)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .animation(reduceMotion ? nil : Motion.peel, value: isOn)
        .animation(reduceMotion ? nil : Motion.pop, value: isCopied)
        .onHover { hover.isOn = $0 }
        .onTapGesture { copy() }
        .contextMenu {
            ForEach(ColorFormat.allCases) { format in Button("Copy \(format.title)") { copy(as: format) } }
            Button("Copy Serial Number") { controller.copySerial(pin.serial) }
            Button("Find on the Wall") {
                withAnimation(reduceMotion ? nil : Motion.glide) {
                    controller.wall.side = .wall
                    controller.wall.fly(to: WallPins.nearest(to: pin.hex))
                }
            }
            Divider()
            Button("Change…") { withAnimation(reduceMotion ? nil : Motion.glide) { controller.open(ColorDraft(changing: pin), on: surface) } }
            Button("Delete", role: .destructive) { withAnimation(reduceMotion ? nil : Motion.glide) { controller.deletePin(pin) } }
        }
        .accessibilityElement()
        .accessibilityLabel("\(pin.name), \(pin.serial), \(pin.color.hexString)")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { copy() }
    }

    private func copy(as format: ColorFormat? = nil) {
        controller.wall.selectedPin = pin.id
        controller.copyPickedColor(as: format)
    }
}

// MARK: - Making a color

/// Mixes a color to copy, or changes one you saved.
struct ColorComposer: View {
    @Bindable var controller: PastabilityController
    @FocusState private var focus: Field?
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field { case name, code, note }

    private var draft: Binding<ColorDraft> {
        Binding(
            get: { controller.wall.draft ?? ColorDraft(number: controller.colors.nextNumber, color: ParsedColor(red: 0, green: 0, blue: 0), origin: .mixed) },
            set: { if controller.wall.draft != nil { controller.wall.draft = $0 } }
        )
    }

    var body: some View {
        let value = draft.wrappedValue
        HStack(alignment: .top, spacing: 26) {
            VStack(alignment: .leading, spacing: 12) {
                swatch(value)
                HStack(spacing: 8) {
                    ReadableOn(color: value.color)
                    Text("As text on\nwhite and black").font(.system(size: 11)).foregroundStyle(tone.tertiary)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("Goes well with").font(.system(size: 11.5, weight: .bold)).foregroundStyle(tone.secondary)
                    HStack(spacing: 5) {
                        ForEach(Self.friends(of: value.value), id: \.name) { friend in
                            Button { draft.wrappedValue.use(friend.color) } label: {
                                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(friend.color))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Brand.ink, lineWidth: 1.5))
                                    .frame(width: 29, height: 25)
                            }
                            .buttonStyle(DipButtonStyle(depth: 0.86))
                            .help("\(friend.name): \(friend.color.hexString)")
                            .accessibilityLabel("Use \(friend.name.lowercased()), \(friend.color.hexString)")
                        }
                    }
                }
            }
            .frame(width: 180)
            VStack(alignment: .leading, spacing: value.editing == nil ? 16 : 11) {
                HStack(spacing: 8) {
                    if value.editing != nil {
                        TextField("Name", text: Binding(get: { value.name }, set: { draft.wrappedValue.name = $0; draft.wrappedValue.isNamed = !$0.isEmpty }))
                            .fieldBox().focused($focus, equals: .name)
                    }
                    TextField("#RRGGBB", text: Binding(get: { value.code }, set: { draft.wrappedValue.type($0) }))
                        .fieldBox().focused($focus, equals: .code).frame(width: value.editing == nil ? 220 : 128)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(value.isCodeValid ? .clear : tone.danger, lineWidth: 1.5))
                        .help("Any color code works: hex, rgb() or hsl()")
                        .accessibilityLabel("Color code")
                }
                sliders(value)
                if value.editing != nil {
                    TextField("Note: where it’s from, what it’s for", text: draft.note, axis: .vertical)
                        .lineLimit(4, reservesSpace: true).fieldBox().focused($focus, equals: .note)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    closest(value)
                    Spacer(minLength: 0)
                    Button("Cancel") { withAnimation(reduceMotion ? nil : Motion.glide) { controller.wall.draft = nil } }.buttonStyle(.slip())
                    if value.editing == nil {
                        Button("Copy for AI") { copy(as: .agent) }.buttonStyle(.slip()).disabled(!value.isCodeValid)
                    }
                    Button(value.editing == nil ? "Copy Color" : "Save Changes", action: finish).buttonStyle(.slip(.primary)).disabled(!value.isCodeValid)
                }
            }
        }
        .onSubmit(finish)
        .onAppear { focus = value.editing == nil ? .code : .name }
    }

    /// Return copies a new color and saves an old one.
    private func finish() {
        guard draft.wrappedValue.editing != nil else { return copy() }
        guard draft.wrappedValue.isCodeValid else { return }
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.saveDraft() }
    }

    private func copy(as format: ColorFormat? = nil) {
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.copyDraft(as: format) }
    }

    private func swatch(_ value: ColorDraft) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(spacing: 0) {
            ZStack {
                Color(value.color)
                Halftone(color: value.color.luminance > 0.3 ? Brand.ink.opacity(0.13) : Brand.paper.opacity(0.13), spacing: 9, largest: 3)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(value.editing == nil ? value.color.hexString : value.serial).font(.system(size: 15, weight: .black)).foregroundStyle(Brand.ink)
                Text(origin(value)).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(SlipTone.paper.secondary).lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(Brand.paper)
        }
        .frame(width: 176, height: 158)
        .clipShape(shape)
        .overlay(shape.stroke(Brand.ink, lineWidth: 2.5))
        .background { shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2.5)).offset(x: -6, y: -6) }
        .padding(.top, 6)
        .padding(.leading, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(value.serial), \(value.color.hexString)")
    }

    private func origin(_ value: ColorDraft) -> String {
        guard value.editing != nil else { return value.name }
        let day = value.date.formatted(date: .abbreviated, time: .omitted)
        switch value.origin {
        case .screen: return value.source.map { "From \($0), \(day)" } ?? "From your screen, \(day)"
        case .wall: return "From the wall, \(day)"
        case .mixed: return "Mixed by you, \(day)"
        }
    }

    private func sliders(_ value: ColorDraft) -> some View {
        let lch = value.value, most = max(OKLCH.mostChroma(lightness: lch.lightness, hue: lch.hue), 0.001)
        return VStack(spacing: 9) {
            InkSlider(
                title: "Hue", value: Binding(get: { lch.hue / 360 }, set: { hue in draft.wrappedValue.move { $0.hue = hue * 360 } }),
                inks: stride(from: 0.0, through: 360, by: 30).map { Color(OKLCH(lightness: 0.72, chroma: 0.17, hue: $0).color) }
            )
            InkSlider(
                title: "Strength", value: Binding(get: { min(lch.chroma / most, 1) }, set: { part in draft.wrappedValue.move { $0.chroma = part * most } }),
                inks: stride(from: 0.0, through: 1, by: 0.25).map { Color(OKLCH(lightness: lch.lightness, chroma: most * $0, hue: lch.hue).color) }
            )
            InkSlider(
                title: "Light", value: Binding(get: { lch.lightness }, set: { light in
                    let part = min(lch.chroma / most, 1)
                    draft.wrappedValue.move { value in
                        value.lightness = light
                        value.chroma = part * OKLCH.mostChroma(lightness: light, hue: value.hue)
                    }
                }),
                inks: stride(from: 0.0, through: 1, by: 0.125).map { light in
                    Color(OKLCH(lightness: light, chroma: OKLCH.mostChroma(lightness: light, hue: lch.hue) * min(lch.chroma / most, 1), hue: lch.hue).color)
                }
            )
        }
        .padding(.vertical, 3)
    }

    private func closest(_ value: ColorDraft) -> some View {
        let near = ColorAtlas.nearest(to: value.color)
        let isSame = near.hexString == value.color.hexString
        return Button { draft.wrappedValue.use(near.color) } label: {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(near.color)).frame(width: 18, height: 18)
                Text(isSame ? "On the wall as \(near.serial)" : "Closest on the wall: \(near.serial)").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tone.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle())
        .disabled(isSame)
        .help(isSame ? near.name : "Use \(near.name) instead")
    }

    private struct Friend { let name: String; let color: ParsedColor }

    /// Neighbors and opposites on the color circle.
    private static func friends(of value: OKLCH) -> [Friend] {
        [("Opposite", 180.0, 0.0), ("Neighbor", 35, 0), ("Other neighbor", -35, 0), ("Third", 120, 0), ("Lighter", 0, value.lightness > 0.7 ? -0.28 : 0.24)].map { name, turn, light in
            let hue = (value.hue + turn + 360).truncatingRemainder(dividingBy: 360)
            return Friend(name: name == "Lighter" && light < 0 ? "Darker" : name, color: OKLCH(lightness: min(max(value.lightness + light, 0.12), 0.97), chroma: max(value.chroma, 0.02), hue: hue).color)
        }
    }
}

/// A slider drawn like a strip of ink, with a paper handle.
struct InkSlider: View {
    let title: String
    @Binding var value: Double
    let inks: [Color]
    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(tone.secondary).frame(width: 56, alignment: .leading)
            GeometryReader { room in
                let handle: CGFloat = 20, travel = room.size.width - handle
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: inks, startPoint: .leading, endPoint: .trailing))
                        .overlay(Capsule().stroke(Brand.ink, lineWidth: 2))
                        .frame(height: 16)
                    Circle().fill(Brand.paper).overlay(Circle().stroke(Brand.ink, lineWidth: 2.5))
                        .frame(width: handle, height: handle)
                        .scaleEffect(hover.isOn && !reduceMotion ? 1.15 : 1)
                        .offset(x: travel * min(max(value, 0), 1))
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value = min(max(($0.location.x - handle / 2) / travel, 0), 1) })
            }
            .frame(height: 22)
        }
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { value = min(max(value + ($0 == .increment ? 0.02 : -0.02), 0), 1) }
    }
}
