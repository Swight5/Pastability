import PastabilityCore
import SwiftUI

/// Pick a transform, see the result, paste it.
/// Fills the shelf, or floats as a card over the studio.
struct TransformView: View {
    let item: ClipItem
    @Bindable var controller: PastabilityController
    let onDismiss: () -> Void

    @FocusState private var searchFocused: Bool
    @Environment(\.slipTone) private var tone

    private var source: String {
        item.textContent.isEmpty ? (item.ocrText ?? item.title) : item.textContent
    }

    private var actions: [SmartActionID] {
        let query = controller.smartActionFilterText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return SmartActionID.allCases }
        return SmartActionID.allCases.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.category.localizedCaseInsensitiveContains(query)
        }
    }

    private func isLocked(_ action: SmartActionID) -> Bool {
        !controller.plan.hasPro && !SmartActionID.freeActions.contains(action)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Transform").font(.system(size: 14, weight: .semibold)).foregroundStyle(tone.text)
                Text(item.displayTitle(concealed: controller.isConcealed(item)))
                    .font(.system(size: 12))
                    .foregroundStyle(tone.tertiary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                SlipIconButton(symbol: "xmark", label: "Close", shortcut: "Esc", action: onDismiss)
            }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .frame(height: 46)

            HStack(spacing: 14) {
                actionList.frame(width: 270)
                VStack(spacing: 12) {
                    preview
                    buttons
                }
            }
            .padding([.horizontal, .bottom], 16)
        }
        .background(keyCommands)
        .onAppear {
            controller.smartActionFilterText = ""
            controller.selectedSmartAction = SmartPasteEngine.recommendedAction(for: item)
            searchFocused = true
        }
        .onChange(of: controller.smartActionFilterText) {
            if !actions.contains(controller.selectedSmartAction), let first = actions.first {
                controller.selectedSmartAction = first
            }
        }
    }

    private var actionList: some View {
        VStack(spacing: 8) {
            SearchField(
                prompt: "Find a transform", text: $controller.smartActionFilterText,
                focus: $searchFocused, onSubmit: { paste(saving: false) }
            )
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(actions) { action in
                            TransformRow(
                                action: action,
                                isSelected: controller.selectedSmartAction == action,
                                isLocked: isLocked(action)
                            ) { controller.selectedSmartAction = action }
                        }
                        if actions.isEmpty {
                            Text("No transform matches “\(controller.smartActionFilterText)”.")
                                .font(.system(size: 12))
                                .foregroundStyle(tone.tertiary)
                                .padding(.top, 24)
                        }
                    }
                }
                .scrollIndicators(.never)
                .onChange(of: controller.selectedSmartAction) { _, action in proxy.scrollTo(action) }
            }
        }
    }

    /// The result, on paper: this is what will be pasted.
    private var preview: some View {
        let result = SmartPasteEngine.apply(controller.selectedSmartAction, to: source)
        let shown = controller.isConcealed(item) ? SensitiveDataDetector.redact(result) : result
        return ScrollView {
            Text(shown)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(SlipTone.paper.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(12)
        }
        .background(SlipTone.paper.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityLabel("Result")
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            if isLocked(controller.selectedSmartAction) {
                Text("Part of Pro").font(.system(size: 12)).foregroundStyle(tone.tertiary)
                Spacer()
                Button("See What’s in Pro") {
                    onDismiss()
                    controller.showPlan(for: .transforms)
                }
                .buttonStyle(.slip(.primary))
            } else {
                Spacer()
                Button("Save & Paste") { paste(saving: true) }
                    .buttonStyle(.slip())
                    .help("Keep the result as a new clip, then paste it")
                Button { paste(saving: false) } label: { Label("Paste Result", systemImage: "arrow.turn.down.left") }
                    .buttonStyle(.slip(.primary))
            }
        }
    }

    private func paste(saving: Bool) {
        let action = controller.selectedSmartAction
        if isLocked(action), !controller.require(.transforms) {
            onDismiss()
            return
        }
        onDismiss()
        controller.pasteTransformedText(SmartPasteEngine.apply(action, to: source), saveAsNewClip: saving)
    }

    private func move(by delta: Int) {
        guard let index = actions.firstIndex(of: controller.selectedSmartAction) else { return }
        controller.selectedSmartAction = actions[min(max(index + delta, 0), actions.count - 1)]
    }

    private var keyCommands: some View {
        KeyCommands {
            Button("") { move(by: -1) }.keyboardShortcut(.upArrow, modifiers: [])
            Button("") { move(by: 1) }.keyboardShortcut(.downArrow, modifiers: [])
            Button("") { onDismiss() }.keyboardShortcut(.escape, modifiers: [])
        }
    }
}

private struct TransformRow: View {
    let action: SmartActionID
    let isSelected: Bool
    let isLocked: Bool
    let onSelect: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 9) {
                Image(systemName: action.symbolName)
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? tone.text : tone.tertiary)
                    .frame(width: 18)
                Text(action.title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(isSelected ? tone.text : tone.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isLocked {
                    Image(systemName: "lock").font(.system(size: 10.5)).foregroundStyle(tone.tertiary).accessibilityLabel("Pro")
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                isSelected ? tone.fillHover : (hover.isOn ? tone.fill : .clear),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.98))
        .onHover { hover.isOn = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
