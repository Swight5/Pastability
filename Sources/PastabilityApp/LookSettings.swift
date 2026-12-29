import PastabilityCore
import SwiftUI

extension PastabilityController {
    /// Changes the look at once and saves it when the slider comes to rest.
    func changeLook(_ change: (inout ShelfLook) -> Void) {
        change(&settings.look)
        settings.look = settings.look.tidied
        Theme.shared.wear(settings.look)
        onSettingsChanged?()
        lookSave?.cancel()
        lookSave = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            self?.updateSettings { _ in }
        }
    }

    func look<Value>(_ path: WritableKeyPath<ShelfLook, Value>) -> Binding<Value> {
        Binding(get: { self.settings.look[keyPath: path] }, set: { value in self.changeLook { $0[keyPath: path] = value } })
    }
}

/// Everything about how the shelf looks and moves, with the shelf itself on top so each change shows as you make it.
struct LookSettings: View {
    let controller: PastabilityController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let look = controller.settings.look
        VStack(spacing: 0) {
            LookPreview(controller: controller)
                .frame(height: 226)
                .background {
                    LinearGradient(colors: [Color(hex: 0x86AECF), Color(hex: 0xDCCBB7)], startPoint: .top, endPoint: .bottom)
                }
                .clipped()
            Form {
                Section("Ink sets") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                        ForEach(LookPreset.all) { preset in PresetTile(preset: preset, isOn: look == look.wearing(preset)) { wear(preset) } }
                    }
                }
                Section("Logo") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                        ForEach(ShelfLook.Logo.allCases, id: \.self) { logo in
                            LogoTile(logo: logo, isOn: look.logo == logo) { withAnimation(reduceMotion ? nil : Motion.pop) { controller.changeLook { $0.logo = logo } } }
                        }
                        SecretTile()
                    }
                }
                Section("Inks") {
                    InkRow(title: "Highlights", detail: "Buttons and the folded corner", path: \.accentHex, controller: controller)
                    InkRow(title: "Sheet behind", detail: "Slides out behind the card in the middle", path: \.copyHex, controller: controller)
                    InkRow(title: "Clipboard mark", detail: "The dash on what you copied last", path: \.dashHex, controller: controller)
                    InkRow(title: "Paper", detail: "The card in the middle", path: \.paperHex, controller: controller)
                }
                Section("Size") {
                    LookSlider("Shelf width", \.shelfWidth, controller) { "\(Int($0)) pt" }
                    LookSlider("Card width", \.cardWidth, controller) { "\(Int($0)) pt" }
                    LookSlider("Card height", \.cardHeight, controller) { "\(Int($0)) pt" }
                    LookSlider("Cards at the sides", \.sideScale, controller) { "\(Int($0 * 100))%" }
                    LookSlider("Space between", \.gap, controller) { "\(Int($0)) pt" }
                    LookSlider("Text", \.textScale, controller) { "\(Int($0 * 100))%" }
                }
                Section("Comic style") {
                    LookSlider("Dots", \.dots, controller) { $0 < 0.02 ? "None" : "\(Int($0 * 100))%" }
                    LookSlider("Ink lines", \.outline, controller) { String(format: "%.1f pt", $0) }
                    LookSlider("Lean", \.lean, controller) { $0 < 0.1 ? "Straight" : String(format: "%.1f°", $0) }
                    LookSlider("Round corners", \.corner, controller) { "\(Int($0)) pt" }
                    Toggle("Sound effects when you copy, like SNAG!", isOn: controller.look(\.bursts))
                }
                Section("Movement") {
                    LookSlider("Speed", \.speed, controller) { "\(Int($0 * 100))%" }
                    LookSlider("Bounce", \.bounce, controller) { $0 < 0.05 ? "None" : "\(Int($0 * 100))%" }
                    LookSlider("Rest on the notch to open", \.openDelay, controller) { String(format: "%.2f s", $0) }
                    LookSlider("Stay open after you leave", \.closeDelay, controller) { String(format: "%.2f s", $0) }
                }
                Section("On the cards") {
                    Toggle("App icon and time", isOn: controller.look(\.showsDetails))
                    Toggle("Keys for pasting", isOn: controller.look(\.showsNumbers))
                }
                Section {
                    Picker("Icons", selection: controller.look(\.icons)) {
                        Text("Stickers").tag(ShelfLook.Icons.stickers)
                        Text("Symbols").tag(ShelfLook.Icons.symbols)
                        Text("None").tag(ShelfLook.Icons.none)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Names", isOn: controller.look(\.showsNames)).disabled(look.icons == .none)
                    GalleryOrder(controller: controller)
                } header: {
                    Text("Galleries")
                } footer: {
                    SettingsNote("Drag to change the order. Hidden galleries keep their clips.")
                }
                Section {
                    HStack {
                        Button("Take the Quiz Again") { controller.onOpenQuiz?() }
                        Spacer()
                        Button("Back to How It Came", role: .destructive, action: reset).disabled(look == ShelfLook())
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    private func wear(_ preset: LookPreset) {
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.changeLook { $0 = $0.wearing(preset) } }
    }

    private func reset() {
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.changeLook { $0 = ShelfLook() } }
    }
}

private struct LookSlider: View {
    let title: String
    let path: WritableKeyPath<ShelfLook, Double> & Sendable
    let controller: PastabilityController
    let label: (Double) -> String

    init(_ title: String, _ path: WritableKeyPath<ShelfLook, Double> & Sendable, _ controller: PastabilityController, label: @escaping (Double) -> String) {
        (self.title, self.path, self.controller, self.label) = (title, path, controller, label)
    }

    var body: some View {
        let value = controller.look(path)
        LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(value: value, in: ShelfLook.limits[path] ?? 0...1).labelsHidden().frame(width: 220)
                    .accessibilityLabel(title)
                    .accessibilityValue(label(value.wrappedValue))
                Text(label(value.wrappedValue)).monospacedDigit().foregroundStyle(.secondary).frame(width: 62, alignment: .trailing)
            }
        }
        // Double-click the name to put one value back.
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { controller.changeLook { $0[keyPath: path] = ShelfLook()[keyPath: path] } }
        .help("Double-click to put this back")
    }
}

private struct InkRow: View {
    let title: String
    let detail: String
    let path: WritableKeyPath<ShelfLook, String>
    let controller: PastabilityController

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                if !controller.colors.pins.isEmpty {
                    Menu {
                        ForEach(controller.colors.pins.prefix(24)) { pin in
                            Button { set(pin.color.hexString) } label: {
                                Label { Text("\(pin.name), \(pin.serial)") } icon: { Image(nsImage: Self.swatch(pin.color)) }
                            }
                        }
                    } label: {
                        Text("My Colors")
                    }
                    .fixedSize()
                }
                ColorPicker(title, selection: Binding(
                    get: { Color.workspace(controller.settings.look[keyPath: path]) },
                    set: { color in
                        guard let picked = NSColor(color).usingColorSpace(.sRGB) else { return }
                        set(ParsedColor(red: picked.redComponent, green: picked.greenComponent, blue: picked.blueComponent).hexString)
                    }
                ), supportsOpacity: false).labelsHidden()
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }

    private func set(_ hex: String) { controller.changeLook { $0[keyPath: path] = hex } }

    static func swatch(_ color: ParsedColor) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3).fill()
            return true
        }
    }
}

/// A set of inks, shown as the logo's own parts: paper, the sheet behind it, a fold and a dash.
struct PresetTile: View {
    let preset: LookPreset
    let isOn: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                MiniSlip(accent: .workspace(preset.accent), sheet: .workspace(preset.copy), dash: .workspace(preset.dash), paper: .workspace(preset.paper), corner: preset.corner * 0.55, line: preset.outline * 0.75)
                    .frame(height: 46)
                    .rotationEffect(.degrees(hover.isOn && !reduceMotion ? -5 : 0))
                    .scaleEffect(hover.isOn && !reduceMotion ? 1.06 : 1)
                Text(preset.name).font(.system(size: 10.5, weight: isOn ? .bold : .medium)).foregroundStyle(isOn ? .primary : .secondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background(isOn ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle())
        .animation(reduceMotion ? nil : Motion.pop, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityLabel(preset.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension LogoArt {
    static func image(_ logo: ShelfLook.Logo) -> NSImage? { outfits[logo.rawValue].flatMap { NSImage(data: Data($0.utf8)) } }
    static let awakeImage = NSImage(data: Data(awake.utf8)) ?? NSImage()
    static let asleepImage = NSImage(data: Data(asleep.utf8)) ?? NSImage()
}

/// One outfit of the logo.
struct LogoTile: View {
    let logo: ShelfLook.Logo
    let isOn: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            TileFace(image: LogoArt.image(logo) ?? NSApp.applicationIconImage, title: logo.title, isOn: isOn, isLit: hover.isOn)
        }
        .buttonStyle(DipButtonStyle())
        .animation(reduceMotion ? nil : Motion.pop, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityLabel("\(logo.title) logo")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Something is under the sheet, and it is not ready yet.
struct SecretTile: View {
    @MainActor final class Sleeper: ObservableObject {
        @Published private(set) var pokes = 0
        @Published private(set) var isAsleep = false
        private var nap: Task<Void, Never>?

        func poke() {
            pokes += 1
            isAsleep = true
            nap?.cancel()
            nap = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                self?.isAsleep = false
            }
        }
    }

    @StateObject private var sleeper = Sleeper()
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let words = ["???", "Not yet.", "Still not yet.", "Ow.", "Next time.", "It has a name."]

    var body: some View {
        Button(action: sleeper.poke) {
            TileFace(image: sleeper.isAsleep ? LogoArt.asleepImage : LogoArt.awakeImage, title: Self.words[sleeper.pokes % Self.words.count], isOn: false, isLit: hover.isOn)
        }
        .buttonStyle(DipButtonStyle())
        .animation(reduceMotion ? nil : Motion.pop, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityLabel("Something that is not ready yet")
    }
}

private struct TileFace: View {
    let image: NSImage
    let title: String
    let isOn: Bool
    let isLit: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: 52, height: 52)
                .rotationEffect(.degrees(isLit && !reduceMotion ? -5 : 0))
                .scaleEffect(isLit && !reduceMotion ? 1.06 : 1)
            Text(title).font(.system(size: 10.5, weight: isOn ? .bold : .medium)).foregroundStyle(isOn ? .primary : .secondary)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(isOn ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// The slip from the logo, in any inks.
struct MiniSlip: View {
    let accent: Color
    let sheet: Color
    let dash: Color
    let paper: Color
    var corner: CGFloat = 8
    var line: CGFloat = 2

    var body: some View {
        GeometryReader { room in
            let shift = max(room.size.height * 0.05, 2.5)
            let height = room.size.height - shift - line, width = min(room.size.width - shift - line, room.size.height * 1.1)
            let fold = height * 0.34
            let front = SlipShape(radius: corner, fold: fold, peel: 1), flap = SlipFlap(radius: corner, fold: fold, peel: 1)
            ZStack {
                // The sheet behind has the same cut corner, as in the logo.
                front.fill(sheet).overlay(front.stroke(Brand.ink, lineWidth: line)).offset(x: -shift, y: -shift)
                front.fill(paper)
                front.stroke(Brand.ink, lineWidth: line)
                flap.fill(accent)
                flap.stroke(Brand.ink, style: StrokeStyle(lineWidth: line, lineJoin: .round))
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(dash).overlay(RoundedRectangle(cornerRadius: 2, style: .continuous).stroke(Brand.ink, lineWidth: 1))
                    .frame(width: width * 0.24, height: height * 0.12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(height * 0.16)
            }
            .frame(width: width, height: height)
            .offset(x: shift / 2, y: shift / 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Order of the galleries

private final class RowDrag: ObservableObject {
    @Published var key: String?
    @Published var offset: CGFloat = 0
    var start = 0
}

/// The galleries in their order on the shelf. Drag a row, hide it, or give it another sticker.
private struct GalleryOrder: View {
    let controller: PastabilityController
    @StateObject private var drag = RowDrag()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let row: CGFloat = 34

    var body: some View {
        let galleries = controller.allGalleries
        VStack(spacing: 0) {
            ForEach(Array(galleries.enumerated()), id: \.element.id) { index, gallery in
                let isDragged = drag.key == gallery.key
                OrderRow(gallery: gallery, controller: controller, isDragged: isDragged)
                    .frame(height: Self.row)
                    .offset(y: isDragged ? drag.offset : 0)
                    .zIndex(isDragged ? 1 : 0)
                    .gesture(
                        DragGesture(minimumDistance: 3, coordinateSpace: .global)
                            .onChanged { value in
                                if drag.key == nil { (drag.key, drag.start) = (gallery.key, index) }
                                let now = galleries.firstIndex { $0.key == drag.key } ?? index
                                let wanted = min(max(drag.start + Int((value.translation.height / Self.row).rounded()), 0), galleries.count - 1)
                                if wanted != now { move(from: now, to: wanted) }
                                drag.offset = value.translation.height - CGFloat(wanted - drag.start) * Self.row
                            }
                            .onEnded { _ in withAnimation(reduceMotion ? nil : Motion.glide) { (drag.key, drag.offset) = (nil, 0) } }
                    )
                    .accessibilityAction(named: "Move Up") { if index > 0 { move(from: index, to: index - 1) } }
                    .accessibilityAction(named: "Move Down") { if index < galleries.count - 1 { move(from: index, to: index + 1) } }
            }
        }
    }

    private func move(from old: Int, to new: Int) {
        var keys = controller.allGalleries.map(\.key)
        guard keys.indices.contains(old), keys.indices.contains(new) else { return }
        keys.insert(keys.remove(at: old), at: new)
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.changeLook { $0.galleryOrder = keys } }
    }
}

private struct OrderRow: View {
    let gallery: GalleryInfo
    let controller: PastabilityController
    let isDragged: Bool
    @StateObject private var hover = HoverState()

    var body: some View {
        let isHidden = controller.settings.look.hiddenGalleries.contains(gallery.key)
        HStack(spacing: 9) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            PerkyDoodle(doodle: gallery.doodle, size: 24, isHovered: hover.isOn || isDragged)
            Text(gallery.title).foregroundStyle(isHidden ? .secondary : .primary)
            Spacer()
            Menu("Sticker") {
                ForEach([gallery.doodle] + Doodle.choices.filter { $0 != gallery.doodle }, id: \.self) { doodle in
                    Button { stick(doodle) } label: { Label { Text(doodle.title) } icon: { Image(nsImage: doodle.image(size: 18)) } }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .opacity(hover.isOn ? 1 : 0)
            Button(isHidden ? "Show" : "Hide", systemImage: isHidden ? "eye.slash" : "eye") {
                controller.changeLook { look in
                    if isHidden { look.hiddenGalleries.removeAll { $0 == gallery.key } } else { look.hiddenGalleries.append(gallery.key) }
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(isHidden ? .tertiary : .secondary)
            // One gallery with everything in it always stays.
            .disabled(gallery.id == .all)
            .help(gallery.id == .all ? "This one always shows" : (isHidden ? "Show on the shelf" : "Hide from the shelf"))
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background {
            if isDragged { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.background).shadow(color: .black.opacity(0.3), radius: 6, y: 3) }
        }
        .contentShape(Rectangle())
        .onHover { hover.isOn = $0 }
    }

    private func stick(_ doodle: Doodle) {
        if case .mine(let id) = gallery.id {
            controller.changeWorkspace(id) { $0.sticker = doodle.rawValue }
        } else {
            controller.changeLook { $0.stickers[gallery.key] = doodle.rawValue }
        }
    }
}

// MARK: - The preview

/// The shelf with a few made-up clips, drawn by the same views as the real one. Click it to see it move.
struct LookPreview: View {
    let controller: PastabilityController
    @StateObject private var turn = TapCount()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let samples: [ClipItem] = {
        func clip(_ text: String, _ minutes: Double, pinned: Bool = false) -> ClipItem {
            var clip = ClipClassifier.classifyText(text, sourceAppName: nil, sourceBundleID: nil)
            clip.createdAt = Date().addingTimeInterval(-minutes * 60)
            clip.isPinned = pinned
            return clip
        }
        return [
            clip("The newest thing you copied is always in the middle, right where you need it.", 1),
            clip("https://pastability-app.vercel.app", 6),
            clip("let plane = fold(paper)\nplane.color = .orange\nplane.fly(to: notch)", 24),
            clip("#2EC47A", 60),
            clip("Milk, eggs, a very large pizza", 180),
            clip("Studio address\n14 Harbour Lane, Unit 3", 1500, pinned: true)
        ]
    }()

    var body: some View {
        let look = Theme.shared.look
        let geometry = ShelfLayout.stage
        let size = CGSize(width: look.shelfWidth, height: ShelfLayout.stageHeight + 88)
        GeometryReader { room in
            let scale = min(room.size.width * 0.94 / size.width, (room.size.height - 14) / size.height, 1)
            Button(action: next) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 32)
                    GalleryStrip(controller: controller) { _ in }.frame(height: 26).padding(.horizontal, 14).padding(.vertical, 9).allowsHitTesting(false)
                    ZStack {
                        ForEach(turn.value - 3...turn.value + 3, id: \.self) { place in
                            let away = CGFloat(place - turn.value)
                            card(at: place, isActive: place == turn.value)
                                .scaleEffect(geometry.scale(at: away))
                                .rotationEffect(.degrees(geometry.angle(at: away)))
                                .offset(x: geometry.position(at: away), y: geometry.drop(at: away))
                                .opacity(geometry.opacity(at: away))
                                .zIndex(-abs(Double(away)))
                        }
                    }
                    .frame(width: size.width, height: ShelfLayout.stageHeight)
                    Spacer(minLength: 0)
                }
                .frame(width: size.width, height: size.height)
                .background { ZStack { Color.black; ShelfPrint(color: Brand.orange, strength: look.dots) } }
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .scaleEffect(scale, anchor: .top)
            .frame(width: room.size.width, height: room.size.height, alignment: .top)
        }
        .fontDesign(.rounded)
        .environment(\.slipTone, .ink)
        .environment(\.colorScheme, .dark)
        .help("Click to see it move")
        .accessibilityLabel("Preview of the shelf")
        .onChange(of: look.speed) { next() }
        .onChange(of: look.bounce) { next() }
    }

    private func card(at place: Int, isActive: Bool) -> some View {
        let item = Self.samples[((place % Self.samples.count) + Self.samples.count) % Self.samples.count]
        return ShelfCardFace(
            match: SearchMatch(item: item), controller: controller, isActive: isActive, copyOffset: isActive ? 1 : 0,
            quickKeys: controller.quickKeys(min(abs(place - turn.value) + 1, 9)), isOnClipboard: isActive && turn.value > 0
        )
        .overlay {
            if isActive, turn.value > 0 {
                CopiedBurst(seed: Theme.shared.look.bursts ? turn.value : nil).id(turn.value).modifier(BriefPop())
            }
        }
        .frame(width: ShelfCard.size.width, height: ShelfCard.size.height)
    }

    private func next() {
        withAnimation(reduceMotion ? nil : Motion.glide) { turn.value += 1 }
    }
}

/// Pops in, stays for a moment and leaves.
private struct BriefPop: ViewModifier {
    @StateObject private var state = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(state.isOn || reduceMotion ? 1 : 0.2)
            .opacity(state.isOn ? 1 : 0)
            .task {
                withAnimation(reduceMotion ? nil : Motion.pop) { state.isOn = true }
                try? await Task.sleep(for: .milliseconds(850))
                withAnimation(.easeOut(duration: 0.18)) { state.isOn = false }
            }
    }
}
