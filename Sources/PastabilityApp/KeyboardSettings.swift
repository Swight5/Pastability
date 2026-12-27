import PastabilityCore
import SwiftUI

/// The keyboard in front of you, drawn. Pick what to change, then press the keys.
struct KeyboardSettings: View {
    let controller: PastabilityController
    @StateObject private var recorder: KeyRecorder
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(controller: PastabilityController) {
        self.controller = controller
        _recorder = StateObject(wrappedValue: KeyRecorder(controller: controller))
    }

    private var anim: Animation? { reduceMotion ? nil : Motion.snap }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            KeyboardDrawing(recorder: recorder)
            bubble
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                ForEach(ShortcutAction.allCases) { action in
                    ShortcutRow(action: action, controller: controller, recorder: recorder)
                }
                Button("Reset All Shortcuts") { withAnimation(anim) { recorder.reset() } }
                    .buttonStyle(.link)
                    .disabled(controller.settings.shortcuts == .standard)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .fontDesign(.rounded)
        .onAppear { recorder.start() }
        .onDisappear { recorder.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in recorder.cancel() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(recorder.keyboard.name).font(.system(size: 17, weight: .heavy))
            if !recorder.keyboard.isBuiltIn || recorder.keyboards.count > 1 {
                Text("Press any key to switch keyboards").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Menu("Looks different?") {
                if recorder.keyboards.count > 1 {
                    ForEach(recorder.keyboards) { keyboard in Button(keyboard.name) { recorder.keyboard = keyboard } }
                    Divider()
                }
                Picker("Shape", selection: $recorder.keyboard.shape) {
                    ForEach(KeyboardInfo.Shape.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                Toggle("Number pad", isOn: $recorder.keyboard.hasNumberPad)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    /// Says what is going on, the way a comic would.
    private var bubble: some View {
        let message = recorder.message ?? .init(text: "Hold ⌃, ⌥, ⇧ or ⌘ to see what they do. Click a shortcut below to change it.", tone: .plain)
        return HStack(spacing: 8) {
            DoodleView(doodle: message.tone == .bad ? .lock : (message.tone == .good ? .star : .keyboard), size: 24, edge: false, isLively: recorder.recording != nil)
            Text(message.text).font(.system(size: 13, weight: .bold)).foregroundStyle(Brand.ink)
            Spacer(minLength: 4)
            if recorder.recording != nil {
                Text("esc cancels, ⌫ clears").font(.system(size: 11.5, weight: .medium)).foregroundStyle(SlipTone.paper.secondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            shape.fill(message.tone == .bad ? Color(hex: 0xFFD7D0) : Brand.paper).overlay(shape.stroke(Brand.ink, lineWidth: 2))
        }
        .animation(anim, value: message)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The drawing

struct KeyboardDrawing: View {
    @ObservedObject var recorder: KeyRecorder

    var body: some View {
        let plan = KeyboardPlan.plan(for: recorder.keyboard)
        GeometryReader { room in
            let unit = min((room.size.width - 20) / plan.size.width, 45)
            ZStack(alignment: .topLeading) {
                ForEach(plan.caps) { cap in
                    KeyView(cap: cap, unit: unit, recorder: recorder)
                        .frame(width: cap.frame.width * unit, height: cap.frame.height * unit)
                        .offset(x: cap.frame.minX * unit, y: cap.frame.minY * unit)
                }
            }
            .frame(width: plan.size.width * unit, height: plan.size.height * unit, alignment: .topLeading)
            .padding(8)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2.5)).offset(x: -5, y: -5)
                shape.fill(Color(hex: 0x35302C)).overlay {
                    Halftone(color: .white.opacity(0.07), spacing: 9, largest: 3).clipShape(shape)
                }
                .overlay(shape.stroke(Brand.ink, lineWidth: 2.5))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(CGSize(width: plan.size.width * 45 + 20, height: plan.size.height * 45 + 20), contentMode: .fit)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(recorder.keyboard.name)
    }
}

/// The tall Return key has a step on its left side.
private nonisolated struct KeyShape: Shape {
    var radius: CGFloat
    var step: CGFloat

    func path(in rect: CGRect) -> Path {
        guard step > 0 else { return Path(roundedRect: rect, cornerRadius: radius, style: .continuous) }
        let middle = rect.midY - 2
        let points = [
            CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX + step, y: rect.maxY), CGPoint(x: rect.minX + step, y: middle), CGPoint(x: rect.minX, y: middle)
        ]
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        for index in 1...6 { path.addArc(tangent1End: points[index % 6], tangent2End: points[(index + 1) % 6], radius: index == 4 ? min(radius, 3) : radius) }
        path.closeSubpath()
        return path
    }
}

private struct KeyView: View {
    let cap: KeyCap
    let unit: CGFloat
    @ObservedObject var recorder: KeyRecorder
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isSmall = cap.frame.height < 1
        let isDown = recorder.pressed.contains(cap.code) || (cap.modifier.map { recorder.sticky.contains($0) } ?? false)
        let action = recorder.action(on: cap.code)
        let isLanded = action != nil && action == recorder.landed
        let isTaken = recorder.isTaken(cap.code)
        let shape = KeyShape(radius: min(unit * 0.17, 8), step: cap.step * unit)
        let lip: CGFloat = isSmall ? 1.5 : max(unit * 0.07, 2)
        let face = isDown ? Brand.orange : (action.map { Color(hex: $0.ink) } ?? (cap.modifier != nil || cap.frame.width > 1 && cap.code != 49 ? SlipTone.paper.well : Brand.paper))

        Button { withAnimation(reduceMotion ? nil : Motion.snap) { recorder.click(cap) } } label: {
            ZStack {
                shape.fill(Brand.ink).offset(y: lip)
                shape.fill(face)
                shape.stroke(Brand.ink, lineWidth: unit > 34 ? 1.8 : 1.3)
                legend(action: action, isDown: isDown, isSmall: isSmall)
            }
            .padding(unit * 0.035)
            .padding(.bottom, lip)
            .offset(y: isDown ? lip : 0)
            .opacity(isTaken ? 0.28 : 1)
            .scaleEffect(isLanded && !reduceMotion ? 1.22 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.94))
        .zIndex(isLanded ? 2 : (isDown ? 1 : 0))
        .animation(reduceMotion ? nil : Motion.snap, value: isDown)
        .animation(reduceMotion ? nil : Motion.pop, value: isLanded)
        .animation(reduceMotion ? nil : Motion.snap, value: action)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isTaken)
        .onHover { hover.isOn = $0 }
        .help(tip(action, isTaken: isTaken))
        .accessibilityLabel(KeyNames.name(of: cap.code) + (action.map { ", \($0.title)" } ?? ""))
        .accessibilityAddTraits(isDown ? .isSelected : [])
    }

    @ViewBuilder
    private func legend(action: ShortcutAction?, isDown: Bool, isSmall: Bool) -> some View {
        let name = KeyNames.name(of: cap.code)
        let ink = isDown ? Brand.onOrange : Brand.ink
        if cap.code == KeyboardPlan.touchID {
            Image(systemName: "touchid").font(.system(size: unit * 0.4, weight: .semibold)).foregroundStyle(ink.opacity(0.45))
        } else if let action, !isSmall {
            ZStack(alignment: .topLeading) {
                Text(name).font(.system(size: unit * 0.25, weight: .heavy)).foregroundStyle(ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, unit * 0.11).padding(.top, unit * 0.06)
                PerkyDoodle(doodle: action.doodle, size: unit * 0.56, edge: false, isHovered: hover.isOn)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, unit * 0.05).padding(.bottom, unit * 0.04)
            }
        } else {
            let isWord = name.count > 1
            Text(name)
                .font(.system(size: isSmall ? unit * 0.24 : (isWord ? unit * 0.25 : unit * 0.36), weight: .bold))
                .foregroundStyle(ink.opacity(cap.code == 49 ? 0.45 : 1))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private func tip(_ action: ShortcutAction?, isTaken: Bool) -> String {
        if isTaken, case .refused(let reason) = ShortcutMap.judge(KeyCombo(cap.code, recorder.modifiers)) { return reason }
        return action?.title ?? ""
    }
}

// MARK: - The list

private struct ShortcutRow: View {
    let action: ShortcutAction
    let controller: PastabilityController
    @ObservedObject var recorder: KeyRecorder
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isOn = recorder.recording == action
        let combo = controller.settings.shortcuts[action]
        let isOff = action == .quickPaste && !controller.settings.quickPasteEnabled
        HStack(spacing: 8) {
            Button { withAnimation(reduceMotion ? nil : Motion.snap) { recorder.record(action) } } label: {
                HStack(spacing: 9) {
                    PerkyDoodle(doodle: action.doodle, size: 25, isOn: isOn, isHovered: hover.isOn)
                    Text(action.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    if isOn {
                        ComboCaps(keys: recorder.modifiers.isEmpty ? ["Press keys"] : recorder.modifiers.symbols.map(String.init) + ["…"], isWaiting: true)
                    } else if let combo, !isOff {
                        ComboCaps(keys: combo.modifiers.symbols.map(String.init) + [action == .quickPaste ? "1–9" : KeyNames.name(of: combo.keyCode)])
                    } else {
                        Text("No keys").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Change these keys")
            if hover.isOn, !isOn, combo != nil, !isOff {
                Button("Remove", systemImage: "xmark.circle.fill") { withAnimation(reduceMotion ? nil : Motion.snap) { recorder.clear(action) } }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary).help("Use no keys for this")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            shape.fill(isOn ? AnyShapeStyle(Brand.orange.opacity(0.22)) : AnyShapeStyle(.quaternary.opacity(hover.isOn ? 0.9 : 0.55)))
                .overlay(shape.strokeBorder(isOn ? Brand.orange : .clear, lineWidth: 2))
        }
        .onHover { hover.isOn = $0 }
        .animation(reduceMotion ? nil : Motion.snap, value: isOn)
    }
}

/// Small paper keys with what is printed on them.
struct ComboCaps: View {
    let keys: [String]
    var isWaiting = false
    var size: CGFloat = 22

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: size * 0.55, weight: .heavy, design: .rounded))
                    .foregroundStyle(isWaiting ? Brand.onOrange : Brand.ink)
                    .padding(.horizontal, size * 0.26)
                    .frame(minWidth: size, minHeight: size)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        shape.fill(Brand.ink).offset(y: 2)
                        shape.fill(isWaiting ? Brand.orange : Brand.paper).overlay(shape.stroke(Brand.ink, lineWidth: 1.4))
                    }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}
