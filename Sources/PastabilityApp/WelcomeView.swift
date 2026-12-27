import AppKit
import PastabilityCore
import SwiftUI

/// The answers so far, and which page is showing.
final class QuizModel: ObservableObject {
    enum Step: Int, CaseIterable { case hello, purposes, order, colors, energy, opening, result, tryIt }

    @Published private(set) var step: Step
    @Published private(set) var goesForward = true
    @Published var profile: Profile { didSet { if step.rawValue >= Step.colors.rawValue { showInks() } } }
    @Published var copiedClip: ClipItem?
    @Published var openedShelf = false

    let controller: PastabilityController
    /// On a new install the quiz ends with trying the app out.
    let isFirstRun: Bool
    private var hasOwnOrder: Bool
    private var before: (settings: PastabilitySettings, workspaces: [WorkspaceItem])?

    init(controller: PastabilityController, isFirstRun: Bool, step: Step = .hello) {
        self.controller = controller
        self.isFirstRun = isFirstRun
        self.step = step
        profile = controller.settings.profile ?? Profile()
        hasOwnOrder = controller.settings.profile != nil
    }

    /// The questions, for the row of panels at the top.
    static let questions: [Step] = [.purposes, .order, .colors, .energy, .opening]

    func go(to next: Step) {
        goesForward = next.rawValue > step.rawValue
        if next == .order, !hasOwnOrder { profile.order = Profile.suggestedOrder(for: profile.purposes) }
        step = next
        if next == .result { apply() }
        if next.rawValue >= Step.colors.rawValue { showInks() }
    }

    func next() { if let next = Step(rawValue: step.rawValue + 1) { go(to: next) } }
    func back() { if let last = Step(rawValue: step.rawValue - 1) { go(to: last) } }

    func toggle(_ purpose: Profile.Purpose) {
        if let index = profile.purposes.firstIndex(of: purpose) { profile.purposes.remove(at: index) } else { profile.purposes.append(purpose) }
    }

    func toggle(color hex: String) {
        if let index = profile.colors.firstIndex(of: hex) {
            profile.colors.remove(at: index)
        } else {
            if profile.colors.count == 3 { profile.colors.removeLast() }
            profile.colors.append(hex)
        }
    }

    func move(_ kind: ClipKind, to place: Int) {
        guard let index = profile.order.firstIndex(of: kind), profile.order.indices.contains(place), place != index else { return }
        hasOwnOrder = true
        profile.order.insert(profile.order.remove(at: index), at: place)
    }

    // MARK: Using the answers

    /// The window itself takes on the colors as they are picked.
    private func showInks() { Theme.shared.wear(profile.applied(to: controller.settings).look) }

    private func apply() {
        if before == nil { before = (controller.settings, controller.workspaces) }
        controller.updateSettings { [profile] settings in
            settings = profile.applied(to: settings)
            settings.hasSeenQuiz = true
        }
        controller.useGalleries(for: profile)
    }

    var canPutBack: Bool { before != nil }

    /// Everything as it was before the quiz.
    func putBack() {
        guard let before else { return }
        controller.updateSettings {
            $0 = before.settings
            $0.hasSeenQuiz = true
        }
        controller.replaceWorkspaces(before.workspaces)
        self.before = nil
    }

    /// The window closed. Colors that were only being tried on go back.
    func close() { Theme.shared.wear(controller.settings.look) }
}

/// Asks what you use Pastability for and arranges the shelf around the answers. On a new install it also shows how to start.
struct WelcomeView: View {
    static let size = CGSize(width: 780, height: 590)

    let controller: PastabilityController
    let onFinish: () -> Void
    @StateObject private var quiz: QuizModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let tone = SlipTone.ink

    init(controller: PastabilityController, quiz: QuizModel, onFinish: @escaping () -> Void) {
        self.controller = controller
        self.onFinish = onFinish
        _quiz = StateObject(wrappedValue: quiz)
    }

    private var anim: Animation? { reduceMotion ? nil : Motion.glide }

    var body: some View {
        VStack(spacing: 0) {
            top.frame(height: 40)
            ZStack {
                page
                    .id(quiz.step)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: quiz.goesForward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: quiz.goesForward ? .leading : .trailing).combined(with: .opacity)
                    ))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottom.frame(height: 48)
        }
        .padding(.init(top: 26, leading: 40, bottom: 24, trailing: 40))
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            ZStack {
                Color(hex: 0x0D0C0B)
                Halftone(color: Brand.cobalt.opacity(0.5), spacing: 11, largest: 4).frame(width: 340, height: 210).scaleEffect(x: 1, y: -1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                Halftone(color: Brand.orange.opacity(0.34), spacing: 11, largest: 4).frame(width: 300, height: 170).scaleEffect(x: -1, y: 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                ActionBurst(color: Brand.orange.opacity(0.35)).id(quiz.step)
            }
        }
        .clipped()
        .ignoresSafeArea()
        .fontDesign(.rounded)
        .environment(\.slipTone, tone)
        .symbolRenderingMode(.monochrome)
        .preferredColorScheme(.dark)
        .tint(Brand.orange)
        .onAppear { controller.launchAtLoginUI = controller.launchAtLoginEnabled }
        .onDisappear { quiz.close() }
        .onChange(of: controller.newlyCapturedID) { _, id in
            withAnimation(anim) { quiz.copiedClip = controller.items.first { $0.id == id } }
        }
        .onChange(of: controller.islandIsExpanded) { _, isOpen in
            if isOpen { withAnimation(anim) { quiz.openedShelf = true } }
        }
    }

    // MARK: Around the page

    private var top: some View {
        let place = QuizModel.questions.firstIndex(of: quiz.step)
        return HStack {
            if quiz.step != .hello, quiz.step != .tryIt {
                Button { withAnimation(anim) { quiz.back() } } label: { Label("Back", systemImage: "chevron.left") }.buttonStyle(.slip())
            }
            Spacer()
            if quiz.step != .hello, quiz.step != .tryIt {
                Button("Skip") { withAnimation(anim) { skip() } }.buttonStyle(.slip()).opacity(place == nil ? 0 : 1).disabled(place == nil)
            }
        }
        .overlay {
            if let place {
                HStack(spacing: -0.5) {
                    ForEach(QuizModel.questions.indices, id: \.self) { index in
                        let panel = ComicPanel(slantsLeft: index > 0, slantsRight: index < QuizModel.questions.count - 1, slant: 5, radius: 2.5)
                        panel.fill(index <= place ? Brand.orange : tone.fill).overlay(panel.stroke(Brand.ink, lineWidth: 1.5))
                            .frame(width: index == place ? 54 : 34, height: 14)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Question \(place + 1) of \(QuizModel.questions.count)")
            }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch quiz.step {
        case .hello: HelloPage(isFirstRun: quiz.isFirstRun)
        case .purposes: PurposePage(quiz: quiz)
        case .order: OrderPage(quiz: quiz)
        case .colors: ColorPage(quiz: quiz)
        case .energy: EnergyPage(quiz: quiz)
        case .opening: OpeningPage(quiz: quiz)
        case .result: ResultPage(quiz: quiz)
        case .tryIt: TryPage(quiz: quiz)
        }
    }

    private var bottom: some View {
        HStack(spacing: 12) {
            switch quiz.step {
            case .hello:
                Spacer()
                Button(quiz.isFirstRun ? "Skip the Quiz" : "Not Now") { withAnimation(anim) { skip() } }.buttonStyle(.slip(size: .large))
                Button("Make It Mine") { withAnimation(anim) { quiz.next() } }.buttonStyle(.slip(.primary, size: .large)).keyboardShortcut(.defaultAction)
                Spacer()
            case .result:
                if quiz.canPutBack, !quiz.isFirstRun {
                    Button("Put Everything Back") {
                        quiz.putBack()
                        onFinish()
                    }
                    .buttonStyle(.slip(size: .large))
                }
                Spacer()
                Button(quiz.isFirstRun ? "Try It Out" : "Looks Good") { if quiz.isFirstRun { withAnimation(anim) { quiz.next() } } else { onFinish() } }
                    .buttonStyle(.slip(.primary, size: .large)).keyboardShortcut(.defaultAction)
            case .tryIt:
                Toggle("Open at login", isOn: Binding(
                    get: { controller.launchAtLoginUI },
                    set: {
                        controller.setLaunchAtLogin($0)
                        controller.launchAtLoginUI = controller.launchAtLoginEnabled
                    }
                ))
                .foregroundStyle(tone.secondary)
                Spacer()
                Button("Start Using Pastability", action: onFinish).buttonStyle(.slip(.primary, size: .large)).keyboardShortcut(.defaultAction)
            default:
                Text(hint).font(.system(size: 12.5, weight: .medium)).foregroundStyle(tone.tertiary)
                Spacer()
                Button("Next") { withAnimation(anim) { quiz.next() } }.buttonStyle(.slip(.primary, size: .large)).keyboardShortcut(.defaultAction)
            }
        }
    }

    private var hint: String {
        switch quiz.step {
        case .purposes: "Your answers stay on this Mac."
        case .order: "You can change this any time in Settings."
        case .colors: quiz.profile.colors.isEmpty ? "No favorites? The usual orange and blue stay." : "Click a color again to take it out."
        default: ""
        }
    }

    /// Without answers nothing changes. A new install still gets to try the app.
    private func skip() {
        quiz.close()
        if quiz.isFirstRun { quiz.go(to: .tryIt) } else { onFinish() }
    }
}

// MARK: - Pages

private struct PageTitle: View {
    let title: String
    let detail: String
    @Environment(\.slipTone) private var tone

    var body: some View {
        VStack(spacing: 5) {
            Text(title).font(.system(size: 30, weight: .black)).foregroundStyle(tone.text)
            Text(detail).font(.system(size: 14.5, weight: .medium)).foregroundStyle(tone.secondary)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct HelloPage: View {
    let isFirstRun: Bool
    @Environment(\.slipTone) private var tone

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                ForEach(Array([(Doodle.note, -178.0, -34.0, -12.0), (.chain, -122, 48, 9), (.palette, 124, -46, 10), (.code, 176, 30, -8), (.photo, 58, 74, 7), (.pin, -54, -78, -14)].enumerated()), id: \.offset) { _, spot in
                    DoodleView(doodle: spot.0, size: 46, isLively: true).rotationEffect(.degrees(spot.3)).offset(x: spot.1, y: spot.2)
                }
                AppMark(size: 148)
            }
            .frame(height: 220)
            PageTitle(
                title: isFirstRun ? "Copy now, paste whenever" : "New: a shelf that knows you",
                detail: isFirstRun
                    ? "Five quick questions, and the shelf arranges itself around you.\nEverything stays on this Mac."
                    : "Five quick questions set its order, colors and galleries.\nYour clips stay exactly where they are."
            )
        }
    }
}

private struct PurposePage: View {
    @ObservedObject var quiz: QuizModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static func doodle(_ purpose: Profile.Purpose) -> Doodle {
        switch purpose {
        case .writing: .pencil
        case .coding: .robot
        case .design: .palette
        case .study: .book
        case .work: .briefcase
        case .money: .cash
        case .research: .magnifier
        case .posting: .chat
        case .fun: .gamepad
        }
    }

    var body: some View {
        VStack(spacing: 24) {
            PageTitle(title: "What will you use it for?", detail: "Pick as many as you like, the main one first.")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(196), spacing: 14), count: 3), spacing: 14) {
                ForEach(Profile.Purpose.allCases) { purpose in
                    let rank = quiz.profile.purposes.firstIndex(of: purpose).map { $0 + 1 }
                    QuizTile(isOn: rank != nil, rank: rank) {
                        withAnimation(reduceMotion ? nil : Motion.peel) { quiz.toggle(purpose) }
                    } content: { isHovered in
                        HStack(spacing: 12) {
                            PerkyDoodle(doodle: Self.doodle(purpose), size: 44, edge: rank == nil, isOn: rank != nil, isHovered: isHovered)
                            Text(purpose.title).font(.system(size: 15, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 78)
                    }
                }
            }
        }
    }
}

/// A card that turns to paper when it is picked, with the sheet from the logo behind it.
private struct QuizTile<Content: View>: View {
    let isOn: Bool
    var rank: Int?
    let action: () -> Void
    @ViewBuilder let content: (Bool) -> Content
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Button(action: action) {
            content(hover.isOn)
                .foregroundStyle(isOn ? Brand.ink : SlipTone.ink.text)
                .environment(\.slipTone, isOn ? .paper : .ink)
                .frame(maxWidth: .infinity)
                .background {
                    ZStack {
                        shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2.5)).offset(x: isOn ? -5 : 0, y: isOn ? -5 : 0).opacity(isOn ? 1 : 0)
                        shape.fill(isOn ? Brand.paper : (hover.isOn ? SlipTone.ink.surfaceHover : SlipTone.ink.surface))
                        shape.stroke(isOn ? Brand.ink : SlipTone.ink.hairline, lineWidth: isOn ? 2.5 : 1)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let rank {
                        Text("\(rank)").font(.system(size: 13, weight: .black)).monospacedDigit().foregroundStyle(Brand.onOrange)
                            .frame(width: 25, height: 25)
                            .background { Circle().fill(Brand.orange).overlay(Circle().stroke(Brand.ink, lineWidth: 2)) }
                            .offset(x: 7, y: -8)
                            .transition(.scale)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(DipButtonStyle(depth: 0.96))
        .rotationEffect(.degrees(hover.isOn && !isOn && !reduceMotion ? -0.8 : 0))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private final class CardDrag: ObservableObject {
    @Published var kind: ClipKind?
    @Published var offset: CGFloat = 0
    var start = 0
}

private struct OrderPage: View {
    @ObservedObject var quiz: QuizModel
    @StateObject private var drag = CardDrag()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let pitch: CGFloat = 116

    var body: some View {
        let order = quiz.profile.order
        VStack(spacing: 34) {
            PageTitle(title: "What do you copy most?", detail: "Drag the cards into order. The first one sits right next to All.")
            HStack(spacing: Self.pitch - 104) {
                ForEach(Array(order.enumerated()), id: \.element) { index, kind in
                    let isDragged = drag.kind == kind
                    card(kind, place: index, isDragged: isDragged)
                        .offset(x: isDragged ? drag.offset : 0, y: isDragged && !reduceMotion ? -10 : 0)
                        .zIndex(isDragged ? 1 : 0)
                        .gesture(
                            DragGesture(minimumDistance: 2, coordinateSpace: .global)
                                .onChanged { value in
                                    if drag.kind == nil { withAnimation(reduceMotion ? nil : Motion.snap) { drag.kind = kind }; drag.start = index }
                                    guard let dragged = drag.kind else { return }
                                    let wanted = min(max(drag.start + Int((value.translation.width / Self.pitch).rounded()), 0), order.count - 1)
                                    if quiz.profile.order.firstIndex(of: dragged) != wanted { withAnimation(reduceMotion ? nil : Motion.glide) { quiz.move(dragged, to: wanted) } }
                                    drag.offset = value.translation.width - CGFloat(wanted - drag.start) * Self.pitch
                                }
                                .onEnded { _ in withAnimation(reduceMotion ? nil : Motion.peel) { (drag.kind, drag.offset) = (nil, 0) } }
                        )
                        .accessibilityAction(named: "Move Earlier") { quiz.move(kind, to: index - 1) }
                        .accessibilityAction(named: "Move Later") { quiz.move(kind, to: index + 1) }
                }
            }
        }
    }

    private func card(_ kind: ClipKind, place: Int, isDragged: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        let isFirst = place == 0
        return VStack(spacing: 0) {
            DoodleView(doodle: kind.doodle, size: 56, edge: false, isLively: isDragged).frame(maxHeight: .infinity)
            HStack(spacing: 5) {
                Text("\(place + 1)").foregroundStyle(SlipTone.paper.secondary).contentTransition(.numericText())
                Text(kind.displayName)
            }
            .font(.system(size: 13, weight: .heavy)).foregroundStyle(Brand.ink)
            .frame(maxWidth: .infinity).frame(height: 34).background(kind.ink.opacity(0.45))
        }
        .frame(width: 104, height: 138)
        .background(Brand.paper)
        .clipShape(shape)
        .overlay(shape.stroke(Brand.ink, lineWidth: 2.5))
        .background { shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2.5)).offset(x: isFirst || isDragged ? -5 : 0, y: isFirst || isDragged ? -5 : 0) }
        .rotationEffect(.degrees(reduceMotion ? 0 : (isDragged ? 4 : Double(place) * 1.1 - 2.75)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kind.displayName), number \(place + 1)")
    }
}

private struct ColorPage: View {
    @ObservedObject var quiz: QuizModel
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let inks: [(name: String, hex: String)] = [
        ("Cherry", "#E5383B"), ("Coral", "#FF7A59"), ("Orange", "#E87E24"), ("Amber", "#F2B632"), ("Lemon", "#FFE14D"), ("Lime", "#A4D65E"),
        ("Green", "#2EC47A"), ("Mint", "#7FE0C3"), ("Teal", "#0FA3A3"), ("Sky", "#4CC2F0"), ("Blue", "#2473D8"), ("Indigo", "#5A5CE6"),
        ("Violet", "#8A63D2"), ("Grape", "#B07BFF"), ("Pink", "#FF6FA5"), ("Magenta", "#F0369B"), ("Brown", "#A8703F"), ("Slate", "#6F7F92")
    ]

    var body: some View {
        let theme = Theme.shared
        VStack(spacing: 26) {
            PageTitle(title: "Your colors, favorite first", detail: "Pick up to three. This window changes with you.")
            HStack(spacing: 44) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(58), spacing: 8), count: 6), spacing: 10) {
                    ForEach(Self.inks, id: \.hex) { ink in
                        InkDrop(name: ink.name, hex: ink.hex, rank: quiz.profile.colors.firstIndex(of: ink.hex).map { $0 + 1 }) {
                            withAnimation(reduceMotion ? nil : Motion.peel) { quiz.toggle(color: ink.hex) }
                        }
                    }
                }
                .frame(width: 390)
                VStack(spacing: 14) {
                    MiniSlip(accent: theme.accent, sheet: theme.sheet, dash: theme.dash, paper: Brand.paper, corner: 18, line: 4).frame(width: 178, height: 150)
                    VStack(alignment: .leading, spacing: 6) {
                        role(1, "Buttons and the fold", theme.accent)
                        role(2, "The sheet behind", theme.sheet)
                        role(3, "The clipboard mark", theme.dash)
                    }
                }
            }
        }
    }

    private func role(_ number: Int, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Text("\(number)").font(.system(size: 11.5, weight: .black)).foregroundStyle(tone.tertiary)
            Circle().fill(color).overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 1)).frame(width: 13, height: 13)
            Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(tone.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct InkDrop: View {
    let name: String
    let hex: String
    let rank: Int?
    let action: () -> Void
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isOn = rank != nil
        Button(action: action) {
            ZStack {
                Circle().fill(Brand.paper).frame(width: 56, height: 56).scaleEffect(isOn ? 1 : 0.6).opacity(isOn ? 1 : 0)
                Circle().fill(Color.workspace(hex)).overlay(Circle().stroke(Brand.ink, lineWidth: 2.5)).frame(width: 46, height: 46)
                if let rank {
                    ComicWord(text: "\(rank)", size: 23).transition(.scale)
                }
            }
            .frame(width: 58, height: 58)
            .scaleEffect(hover.isOn && !reduceMotion ? 1.1 : 1)
            .contentShape(Circle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.85))
        .animation(reduceMotion ? nil : Motion.pop, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .help(name)
        .accessibilityLabel(rank.map { "\(name), number \($0)" } ?? name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct EnergyPage: View {
    @ObservedObject var quiz: QuizModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 30) {
            PageTitle(title: "How lively should it be?", detail: "Dots, tilt, bounce and sound effects, all at once.")
            HStack(spacing: 18) {
                ForEach(Profile.Energy.allCases) { energy in
                    let isOn = quiz.profile.energy == energy
                    QuizTile(isOn: isOn) {
                        withAnimation(reduceMotion ? nil : Motion.peel) { quiz.profile.energy = energy }
                    } content: { isHovered in
                        VStack(spacing: 10) {
                            EnergyDemo(energy: energy, plays: isHovered).frame(height: 158).frame(maxWidth: .infinity)
                                .background(.black, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            Text(title(energy)).font(.system(size: 17, weight: .black))
                            Text(detail(energy)).font(.system(size: 12.5, weight: .medium)).opacity(0.75)
                        }
                        .padding(10)
                        .padding(.bottom, 6)
                    }
                    .frame(width: 214)
                }
            }
        }
    }

    private func title(_ energy: Profile.Energy) -> String {
        switch energy {
        case .calm: "Calm"
        case .lively: "Lively"
        case .loud: "Loud"
        }
    }

    private func detail(_ energy: Profile.Energy) -> String {
        switch energy {
        case .calm: "Straight cards, quiet dots"
        case .lively: "A little tilt, a little pop"
        case .loud: "Full comic book"
        }
    }
}

/// Three small cards that move the way each choice does.
private struct EnergyDemo: View {
    let energy: Profile.Energy
    /// Turning true plays it from the start.
    let plays: Bool
    @StateObject private var gathered = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let (dots, lean, damping): (Double, Double, Double) = switch energy {
        case .calm: (0.2, 0, 0.98)
        case .lively: (0.6, 5, 0.7)
        case .loud: (1, 11, 0.42)
        }
        let isOpen = !gathered.isOn || reduceMotion
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            ShelfPrint(color: Brand.orange, strength: dots)
            ForEach([-1.0, 1.0], id: \.self) { side in
                shape.fill(SlipTone.ink.surfaceHover).overlay(shape.stroke(.white.opacity(0.12)))
                    .frame(width: 48, height: 48)
                    .rotationEffect(.degrees(side * lean))
                    .offset(x: isOpen ? side * 63 : 0, y: isOpen ? lean * 0.6 : 0)
            }
            ZStack {
                shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2)).offset(x: isOpen ? -4 : 0, y: isOpen ? -4 : 0)
                shape.fill(Brand.paper).overlay(shape.stroke(Brand.ink, lineWidth: 2))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach([44.0, 34, 40], id: \.self) { Capsule().fill(Brand.ink.opacity(0.75)).frame(width: $0, height: 4.5) }
                }
            }
            .frame(width: 76, height: 76)
            .rotationEffect(.degrees(energy == .loud && isOpen ? -4 : 0))
            if energy != .calm {
                CopiedBurst(size: energy == .loud ? 60 : 38, seed: energy == .loud ? 1 : nil)
                    .offset(x: 30, y: 30)
                    .scaleEffect(isOpen ? 1 : 0.1)
                    .opacity(isOpen ? 1 : 0)
            }
        }
        .onChange(of: plays) { _, plays in
            guard plays, !reduceMotion else { return }
            gathered.isOn = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(90))
                withAnimation(.spring(response: energy == .calm ? 0.45 : 0.4, dampingFraction: damping)) { gathered.isOn = false }
            }
        }
    }
}

private struct OpeningPage: View {
    @ObservedObject var quiz: QuizModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 30) {
            PageTitle(title: "How do you like to open it?", detail: "The keys always work. This decides about the pointer.")
            HStack(spacing: 18) {
                ForEach(Profile.Opening.allCases) { opening in
                    QuizTile(isOn: quiz.profile.opening == opening) {
                        withAnimation(reduceMotion ? nil : Motion.peel) { quiz.profile.opening = opening }
                    } content: { isHovered in
                        VStack(spacing: 10) {
                            picture(opening, isHovered: isHovered).frame(height: 140).frame(maxWidth: .infinity)
                                .background(LinearGradient(colors: [Color(hex: 0x86AECF), Color(hex: 0xDCCBB7)], startPoint: .top, endPoint: .bottom))
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            Text(title(opening)).font(.system(size: 17, weight: .black))
                            Text(detail(opening)).font(.system(size: 12.5, weight: .medium)).opacity(0.75)
                        }
                        .padding(10)
                        .padding(.bottom, 6)
                    }
                    .frame(width: 214)
                }
            }
        }
    }

    private var keys: [String] {
        let combo = quiz.controller.settings.shortcuts[.shelf]
        return combo.map { $0.modifiers.symbols.map(String.init) + [KeyNames.name(of: $0.keyCode)] } ?? ["⌃", "⌘", "V"]
    }

    private func picture(_ opening: Profile.Opening, isHovered: Bool) -> some View {
        let isOpen = isHovered && !reduceMotion
        return ZStack(alignment: .top) {
            UnevenRoundedRectangle(bottomLeadingRadius: isOpen ? 15 : 8, bottomTrailingRadius: isOpen ? 15 : 8, style: .continuous).fill(.black)
                .frame(width: isOpen ? 158 : 72, height: isOpen ? 60 : 18)
                .overlay {
                    HStack(spacing: 5) {
                        ForEach([20.0, 32, 20], id: \.self) { RoundedRectangle(cornerRadius: 4).fill($0 > 30 ? Brand.paper : SlipTone.ink.surfaceHover).frame(width: $0, height: $0) }
                    }
                    .opacity(isOpen ? 1 : 0)
                }
            VStack(spacing: 8) {
                if opening != .keys { DoodleView(doodle: .cursor, size: 34).offset(x: 10) }
                if opening != .pointer { ComboCaps(keys: keys, size: opening == .both ? 24 : 30) }
            }
            .frame(maxHeight: .infinity)
            .padding(.top, isOpen ? 52 : 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? nil : Motion.unfold, value: isOpen)
    }

    private func title(_ opening: Profile.Opening) -> String {
        switch opening {
        case .pointer: "Point at it"
        case .keys: "Press keys"
        case .both: "Both"
        }
    }

    private func detail(_ opening: Profile.Opening) -> String {
        switch opening {
        case .pointer: "Rest on the notch"
        case .keys: "The notch ignores the pointer"
        case .both: "Whichever is closer"
        }
    }
}

private struct ResultPage: View {
    @ObservedObject var quiz: QuizModel
    @Environment(\.slipTone) private var tone

    var body: some View {
        VStack(spacing: 18) {
            PageTitle(title: "Here’s your shelf", detail: "Click it to see it move. Everything can still change in Settings.")
            LookPreview(controller: quiz.controller)
                .frame(height: 246)
                .background(LinearGradient(colors: [Color(hex: 0x86AECF), Color(hex: 0xDCCBB7)], startPoint: .top, endPoint: .bottom))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Brand.ink, lineWidth: 2.5))
            HStack(spacing: 20) {
                ForEach(notes, id: \.text) { note in
                    HStack(spacing: 7) {
                        DoodleView(doodle: note.doodle, size: 24)
                        Text(note.text).font(.system(size: 13, weight: .semibold)).foregroundStyle(tone.secondary)
                    }
                }
            }
        }
    }

    private var notes: [(doodle: Doodle, text: String)] {
        let profile = quiz.profile
        var notes: [(Doodle, String)] = []
        if let first = profile.order.first { notes.append((first.doodle, "\(first.displayName) come first".replacingOccurrences(of: "Text come", with: "Text comes").replacingOccurrences(of: "Code come", with: "Code comes"))) }
        let mine = quiz.controller.workspaces.prefix(2).map(\.name)
        if !profile.purposes.isEmpty, !mine.isEmpty { notes.append((.folder, "Galleries for \(mine.joined(separator: " and "))")) }
        switch profile.opening {
        case .keys: notes.append((.keyboard, "Opens with \(quiz.controller.keys(for: .shelf) ?? "a click")"))
        default: notes.append((.cursor, "Opens when you rest on the notch"))
        }
        return notes
    }
}

/// Each step ticks itself off when you actually do it.
private struct TryPage: View {
    @ObservedObject var quiz: QuizModel
    @Environment(\.slipTone) private var tone

    var body: some View {
        let controller = quiz.controller
        VStack(spacing: 24) {
            PageTitle(title: "Try it out", detail: "Three small things, and you know how it works.")
            VStack(spacing: 12) {
                step(
                    .note, isDone: quiz.copiedClip != nil, title: "Copy something",
                    detail: quiz.copiedClip.map { "Saved: \($0.displayTitle(concealed: controller.isConcealed($0)))" }
                        ?? "Go to any app and press ⌘C. This step ticks itself off."
                ) { EmptyView() }
                step(
                    .stack, isDone: quiz.openedShelf, title: "Open your clips",
                    detail: "Point at the logo by the notch" + (controller.keys(for: .shelf).map { ", or press \($0) anywhere." } ?? ".")
                ) {
                    Button("Open") { controller.onExpandIsland?(true) }.buttonStyle(.slip())
                }
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    step(
                        .wand, isDone: controller.isAccessibilityTrusted, title: "Let it paste for you (optional)",
                        detail: "With Accessibility access, picking a clip pastes it straight into your app."
                    ) {
                        Button("Allow…") { controller.requestAccessibilityPermission() }.buttonStyle(.slip())
                    }
                }
            }
            .frame(width: 560)
        }
    }

    private func step(_ doodle: Doodle, isDone: Bool, title: String, detail: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 14) {
            DoodleView(doodle: doodle, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(tone.text)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(tone.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if isDone {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 21)).foregroundStyle(tone.success).transition(.scale).accessibilityLabel("Done")
            } else {
                action()
            }
        }
        .padding(.leading, 15)
        .padding(.trailing, isDone ? 32 : 15)
        .frame(height: 76)
        .background {
            SlipBackground(tone: tone, radius: 15, fold: 24, peel: isDone ? 1 : 0, copyOffset: isDone ? 1 : 0)
        }
        .accessibilityElement(children: .combine)
    }
}
