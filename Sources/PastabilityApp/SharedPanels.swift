import AppKit
import PastabilityCore
import SwiftUI

// MARK: - Keyboard

/// Hosts invisible buttons that exist only for their keyboard shortcuts.
struct KeyCommands<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ZStack { content }
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }
}

/// Clip shortcuts such as ⌘C overlap with text editing. When someone is working in a text field,
/// the field wins.
enum TextFocus {
    private static var editor: NSTextView? { NSApp.keyWindow?.firstResponder as? NSTextView }

    static func copied() -> Bool {
        guard let editor, editor.selectedRange().length > 0 else { return false }
        editor.copy(nil)
        return true
    }

    static func undid() -> Bool {
        guard let manager = editor?.undoManager, manager.canUndo else { return false }
        manager.undo()
        return true
    }

    static func selectedAll() -> Bool {
        guard let editor, !editor.string.isEmpty else { return false }
        editor.selectAll(nil)
        return true
    }

    static func deletedToLineStart() -> Bool {
        guard let editor, !editor.string.isEmpty else { return false }
        editor.deleteToBeginningOfLine(nil)
        return true
    }
}

/// ↩ pastes, and ⇧↩ pastes without formatting. One button does both, and asks here which it was.
enum ReturnKey {
    static var wantsPlainText: Bool { NSApp.currentEvent.map { $0.type == .keyDown && $0.modifierFlags.contains(.shift) } ?? false }
}

extension NSEvent {
    /// macOS brings ↩ to a window's button for it, but ⇧↩ to none. A window that passes ⇧↩ on as a plain ↩ gets the same button for both.
    var withoutShiftOnReturn: NSEvent {
        guard type == .keyDown, keyCode == 36 || keyCode == 76, modifierFlags.contains(.shift) else { return self }
        return NSEvent.keyEvent(
            with: type, location: locationInWindow, modifierFlags: modifierFlags.subtracting(.shift), timestamp: timestamp, windowNumber: windowNumber,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: isARepeat, keyCode: keyCode
        ) ?? self
    }
}

/// The shortcuts the island and the studio have in common.
struct ClipKeyCommands: View {
    let controller: PastabilityController
    /// The clips in the order this surface shows them.
    let matches: () -> [SearchMatch]
    /// The shelf starts in the middle of its clips, so it says itself which one is active.
    var isShelf = false
    let onTransform: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var active: ClipItem? {
        let matches = matches()
        return (isShelf ? controller.shelfActive(in: matches) : controller.activeMatch(in: matches))?.item
    }

    var body: some View {
        KeyCommands {
            // Arrow keys belong to the text editor while one is open.
            if !controller.isComposing {
                Button("") { move(-1) }.keyboardShortcut(.upArrow, modifiers: [])
                Button("") { move(1) }.keyboardShortcut(.downArrow, modifiers: [])
            }
            Button("") {
                if TextFocus.copied() { return }
                if onColors { controller.copyPickedColor() } else if let active { controller.copyBackItem(active) }
            }
            .keyboardShortcut("c", modifiers: .command)
            Button("") { if !onColors, active != nil { onTransform() } }
                .keyboardShortcut("k", modifiers: .command)
            Button("") {
                withAnimation(reduceMotion ? nil : Motion.glide) {
                    if !onColors {
                        if let active { controller.togglePin(active) }
                    } else if controller.wall.side == .wall, let number = controller.wall.selected {
                        controller.dropPin(on: number, surface: isShelf ? .island : .studio)
                    }
                }
            }
            .keyboardShortcut("p", modifiers: .command)
            Button("") {
                if TextFocus.deletedToLineStart() { return }
                withAnimation(reduceMotion ? nil : Motion.glide) {
                    if onColors {
                        if let pin = controller.pickedColor?.pin { controller.deletePin(pin) }
                    } else if let active { controller.deleteItem(active) }
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            Button("") {
                if controller.latestUndo != nil {
                    withAnimation(reduceMotion ? nil : Motion.glide) { controller.undoLastDelete() }
                } else {
                    _ = TextFocus.undid()
                }
            }
            .keyboardShortcut("z", modifiers: .command)
        }
    }

    /// The color wall is in front, so the keys are about colors.
    private var onColors: Bool { isShelf ? controller.showsColorWall : (controller.gallery == .kind(.color) && controller.wall.side != .copied) }

    private func move(_ delta: Int) {
        withAnimation(reduceMotion ? nil : Motion.glide) {
            if onColors { return controller.stepColor(rows: delta) }
            if isShelf { controller.moveShelf(by: delta) } else { controller.moveSelection(by: delta, in: matches()) }
        }
    }
}

// MARK: - Snippets

struct SnippetList: View {
    @Bindable var controller: PastabilityController
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let snippets = controller.filteredSnippets
        ScrollView {
            LazyVStack(spacing: 8) {
                if controller.showingNewSnippetComposer { SnippetComposer(controller: controller) }
                ForEach(snippets) { snippet in
                    SnippetRow(snippet: snippet, controller: controller)
                }
                if snippets.isEmpty && !controller.showingNewSnippetComposer {
                    EmptyNote(
                        doodle: .scissors,
                        title: controller.searchQuery.isEmpty ? "No snippets yet" : "No snippets match “\(controller.searchQuery)”",
                        message: "Save text you type often, then paste it from here."
                    ) {
                        Button("New Snippet") {
                            withAnimation(reduceMotion ? nil : Motion.glide) { controller.showingNewSnippetComposer = true }
                        }
                        .buttonStyle(.slip(.primary))
                    }
                    .padding(.top, 60)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 64)
        }
        .scrollIndicators(.never)
    }
}

private struct SnippetRow: View {
    let snippet: SnippetItem
    let controller: PastabilityController
    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(snippet.title).font(.system(size: 13, weight: .medium)).foregroundStyle(tone.text).lineLimit(1)
                if !snippet.keyword.isEmpty {
                    Text(snippet.keyword).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(tone.tertiary).fixedSize()
                }
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    SlipIconButton(symbol: "arrow.turn.down.left", label: "Paste Snippet", size: 26) { controller.useSnippet(snippet) }
                    SlipIconButton(symbol: "square.on.square", label: "Copy Snippet", size: 26) { controller.useSnippet(snippet, copyOnly: true) }
                    SlipIconButton(symbol: "trash", label: "Delete Snippet", isDanger: true, size: 26) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.deleteSnippet(snippet) }
                    }
                }
            }
            .frame(height: 26)
            Text(snippet.body)
                .font(.system(size: 12))
                .lineSpacing(2)
                .foregroundStyle(tone.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.init(top: 8, leading: 13, bottom: 12, trailing: 8))
        .background(hover.isOn ? tone.surfaceHover : tone.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .simultaneousGesture(TapGesture(count: 2).onEnded { controller.useSnippet(snippet) })
    }
}

struct SnippetComposer: View {
    @Bindable var controller: PastabilityController
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canSave: Bool {
        !controller.newSnippetTitle.trimmingCharacters(in: .whitespaces).isEmpty
            && !controller.newSnippetBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ComposerCard(title: "New Snippet") {
            HStack(spacing: 8) {
                TextField("Name", text: $controller.newSnippetTitle).fieldBox()
                TextField("/shortcut", text: $controller.newSnippetKeyword).fieldBox().frame(width: 110)
            }
            TextEditor(text: $controller.newSnippetBody).fieldBox().frame(height: 96).accessibilityLabel("Snippet text")
            HStack(spacing: 5) {
                Text("Insert").font(.system(size: 11.5)).foregroundStyle(tone.tertiary)
                ForEach(["date", "time", "uuid", "clipboard"], id: \.self) { name in
                    Button(name) { controller.newSnippetBody += "{{\(name)}}" }
                        .buttonStyle(.slip(size: .small))
                        .help("Filled in each time you paste")
                }
            }
            ComposerButtons(saveTitle: "Save Snippet", canSave: canSave, onCancel: close) {
                let count = controller.snippets.count
                controller.createSnippet(
                    title: controller.newSnippetTitle, keyword: controller.newSnippetKeyword, body: controller.newSnippetBody
                )
                // Keep the draft if saving was refused, for example because the free limit is reached.
                guard controller.snippets.count > count else { return }
                controller.newSnippetTitle = ""
                controller.newSnippetKeyword = ""
                controller.newSnippetBody = ""
                close()
            }
        }
    }

    private func close() {
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.showingNewSnippetComposer = false }
    }
}

struct NoteComposer: View {
    @Bindable var controller: PastabilityController
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ComposerCard(title: "New Note") {
            TextField("Title (optional)", text: $controller.quickNoteTitle).fieldBox()
            TextEditor(text: $controller.quickNoteBody).fieldBox().frame(height: 84).focused($focused).accessibilityLabel("Note")
            ComposerButtons(
                saveTitle: "Save Note",
                canSave: !controller.quickNoteBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                onCancel: close
            ) {
                controller.createQuickNote(title: controller.quickNoteTitle, body: controller.quickNoteBody)
                controller.quickNoteTitle = ""
                controller.quickNoteBody = ""
                close()
            }
        }
        .onAppear { focused = true }
    }

    private func close() {
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.showingQuickNoteComposer = false }
    }
}

struct WorkspaceComposer: View {
    @Bindable var controller: PastabilityController
    @FocusState private var focused: Bool
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let inks = [
        ("Blue", "#2473D8"), ("Sky", "#3FA7D6"), ("Green", "#2EC47A"), ("Yellow", "#F2B632"), ("Orange", "#E87E24"), ("Red", "#C9372C"), ("Pink", "#FF6FA5"), ("Violet", "#8A63D2"), ("Brown", "#A8703F")
    ]

    var body: some View {
        ComposerCard(title: "New Gallery") {
            HStack(spacing: 10) {
                preview
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Name", text: $controller.newWorkspaceName).fieldBox().focused($focused).onSubmit(save)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 22, maximum: 26), spacing: 3)], alignment: .leading, spacing: 3) {
                        ForEach(Self.inks, id: \.1) { name, hex in ink(name, hex) }
                    }
                }
            }
            StickerPicker(selection: $controller.newWorkspaceSticker)
            ComposerButtons(
                saveTitle: "Add Gallery",
                canSave: !controller.newWorkspaceName.trimmingCharacters(in: .whitespaces).isEmpty,
                onCancel: close, onSave: save
            )
        }
        .onAppear { focused = true }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.workspace(controller.newWorkspaceColorHex)).offset(x: 3, y: 3)
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.paper)
            DoodleView(doodle: controller.newWorkspaceSticker, size: 44, edge: false, isLively: true)
        }
        .frame(width: 64, height: 64)
    }

    private func ink(_ name: String, _ hex: String) -> some View {
        let isOn = controller.newWorkspaceColorHex == hex
        return Button { controller.newWorkspaceColorHex = hex } label: {
            Circle().fill(Color.workspace(hex)).frame(width: 16, height: 16)
                .overlay { if isOn { Circle().strokeBorder(Brand.paper, lineWidth: 2).frame(width: 22, height: 22) } }
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.8))
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func save() {
        let count = controller.workspaces.count
        controller.createWorkspace(name: controller.newWorkspaceName, accentHex: controller.newWorkspaceColorHex, sticker: controller.newWorkspaceSticker.rawValue)
        guard controller.workspaces.count > count else { return }
        controller.newWorkspaceName = ""
        close()
    }

    private func close() {
        withAnimation(reduceMotion ? nil : Motion.glide) { controller.showingNewWorkspaceComposer = false }
    }
}

/// All stickers on one sheet.
struct StickerPicker: View {
    @Binding var selection: Doodle

    var body: some View {
        let size: CGFloat = 30
        LazyVGrid(columns: [GridItem(.adaptive(minimum: size, maximum: size + 4), spacing: 2)], spacing: 2) {
            ForEach(Doodle.choices, id: \.self) { doodle in
                StickerChoice(doodle: doodle, size: size, isOn: doodle == selection) { selection = doodle }
            }
        }
    }
}

private struct StickerChoice: View {
    let doodle: Doodle
    let size: CGFloat
    let isOn: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            PerkyDoodle(doodle: doodle, size: size - 7, edge: !isOn, isOn: isOn, isHovered: hover.isOn)
                .frame(width: size, height: size)
                .background(isOn ? Brand.paper : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.85))
        .onHover { hover.isOn = $0 }
        .help(doodle.title)
        .accessibilityLabel(doodle.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ComposerCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.slipTone) private var tone

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.system(size: 14, weight: .heavy)).foregroundStyle(tone.text)
            content
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone.surfaceHover, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

private struct ComposerButtons: View {
    let saveTitle: String
    let canSave: Bool
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        HStack {
            Spacer()
            Button("Cancel", action: onCancel).buttonStyle(.slip())
            Button(saveTitle, action: onSave).buttonStyle(.slip(.primary)).disabled(!canSave)
        }
    }
}

// MARK: - Floating tray

/// Undo, multi-select and the paste queue, stacked above the bottom edge.
struct FloatingTray: View {
    let controller: PastabilityController
    let isCompact: Bool
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var anim: Animation? { reduceMotion ? nil : Motion.glide }

    var body: some View {
        VStack(spacing: 8) {
            if let undo = controller.latestUndo {
                bar {
                    Text(undo.label).foregroundStyle(tone.text)
                    Spacer(minLength: 12)
                    Button("Undo") { withAnimation(anim) { controller.undoLastDelete() } }
                        .buttonStyle(.slip(.primary, size: .small))
                        .help("Undo (⌘Z)")
                }
            }
            if controller.isSelectionMode { selectionBar }
            if !controller.pasteQueue.isEmpty { queueBar }
        }
        .font(.system(size: 12.5))
        .fixedSize(horizontal: !isCompact, vertical: true)
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .animation(anim, value: controller.latestUndo != nil)
        .animation(anim, value: controller.isSelectionMode)
        .animation(anim, value: controller.pasteQueue)
    }

    private var selectionBar: some View {
        bar {
            Text(controller.selectedIDs.isEmpty ? "Select clips" : "\(controller.selectedIDs.count) selected")
                .foregroundStyle(tone.text)
                .monospacedDigit()
                .contentTransition(.numericText())
            Spacer(minLength: 12)
            Group {
                SlipIconButton(symbol: "list.number", label: "Add to Paste Queue") { withAnimation(anim) { controller.enqueueSelected() } }
                SlipIconButton(symbol: "pin", label: "Pin") { withAnimation(anim) { controller.pinSelected(true) } }
                SlipIconButton(symbol: "trash", label: "Delete", isDanger: true) { withAnimation(anim) { controller.deleteSelected() } }
                Button(controller.selectedIDs.count > 1 ? "Merge & Copy" : "Copy") { controller.copyMergedSelection() }
                    .buttonStyle(.slip(.primary, size: .small))
            }
            .disabled(controller.selectedIDs.isEmpty)
            SlipIconButton(symbol: "xmark", label: "Stop Selecting", shortcut: "Esc") { withAnimation(anim) { controller.clearSelection() } }
        }
    }

    private var queueBar: some View {
        bar {
            Image(systemName: "list.number").foregroundStyle(tone.secondary).accessibilityHidden(true)
            Text("\(controller.pasteQueue.count) queued").foregroundStyle(tone.text).monospacedDigit().contentTransition(.numericText())
            if let next = controller.queuedClips.first {
                Text("Next: \(next.displayTitle(concealed: controller.isConcealed(next)))")
                    .foregroundStyle(tone.tertiary)
                    .lineLimit(1)
                    .frame(maxWidth: isCompact ? .infinity : 260, alignment: .leading)
            }
            Spacer(minLength: 8)
            Button("Paste Next") { withAnimation(anim) { controller.pasteNextFromQueue() } }
                .buttonStyle(.slip(.primary, size: .small))
                .help(controller.tip("Paste the next clip in the queue", .pasteNext))
            SlipIconButton(symbol: "xmark", label: "Clear Queue") { withAnimation(anim) { controller.clearQueue() } }
        }
    }

    private func bar(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 6) { content() }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .frame(minWidth: isCompact ? nil : 380)
            .frame(height: 42)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous).fill(tone.surfaceHover)
                    .shadow(color: .black.opacity(0.5), radius: 14, y: 6)
            }
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(tone.hairline))
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - Empty and menu pieces

struct EmptyNote<Actions: View>: View {
    var doodle: Doodle?
    let title: String
    let message: String
    @ViewBuilder let actions: Actions
    @Environment(\.slipTone) private var tone

    var body: some View {
        if let doodle, Theme.shared.look.icons != .none {
            // Without room for the sticker, the words are enough.
            ViewThatFits(in: .vertical) {
                VStack(spacing: 9) {
                    DoodleView(doodle: doodle, size: 50, isLively: true)
                    words
                }
                words
            }
        } else {
            words
        }
    }

    private var words: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 16, weight: .heavy)).foregroundStyle(tone.text)
            Text(message).font(.system(size: 12.5)).foregroundStyle(tone.secondary)
            actions.padding(.top, 10)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 300)
        .frame(maxWidth: .infinity)
    }
}

struct NoClipsNote: View {
    let controller: PastabilityController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A gallery with nothing in it yet, as opposed to a search that found nothing.
    private var emptyGallery: (doodle: Doodle, title: String, message: String)? {
        guard controller.searchQuery.isEmpty, controller.dateRange == .allTime, controller.activeTagFilter == nil else { return nil }
        switch controller.gallery {
        case .pinned: return (.pin, "Nothing pinned yet", "Pin a clip and it stays here, however old it gets.")
        case .mine: return (controller.allGalleries.first { $0.id == controller.gallery }?.doodle ?? .folder, "“\(controller.activeWorkspace?.name ?? "This gallery")” is empty", "Copy something while it’s open, or right-click a clip and choose Move to Gallery.")
        default: return nil
        }
    }

    var body: some View {
        if let emptyGallery {
            EmptyNote(doodle: emptyGallery.doodle, title: emptyGallery.title, message: emptyGallery.message) { EmptyView() }
        } else if controller.isFiltering {
            EmptyNote(doodle: .magnifier, title: "No clips match", message: "Try another word, or show everything.") {
                Button("Show All Clips") { withAnimation(reduceMotion ? nil : Motion.glide) { controller.resetFilters() } }
                    .buttonStyle(.slip(.primary))
            }
        } else {
            EmptyNote(doodle: .stack, title: "Copy something to begin", message: "Text, links, images, colors and files you copy show up here.") { EmptyView() }
        }
    }
}

/// Dates, sort order and clean-up. Used by both surfaces.
struct ViewOptionsMenu: View {
    @Bindable var controller: PastabilityController
    /// Tucks dates and sorting into submenus.
    var isCompact = false

    var body: some View {
        if isCompact {
            Menu("Show") { dates.labelsHidden() }
            Menu("Sort By") { sorting.labelsHidden() }
        } else {
            dates
            sorting
            Divider()
        }
        actions
    }

    private var dates: some View {
        Picker("Show", selection: $controller.dateRange) {
            ForEach(DateRangeFilter.allCases) { Text($0.displayName).tag($0) }
        }
        .pickerStyle(.inline)
    }

    private var sorting: some View {
        Picker("Sort By", selection: $controller.sortOrder) {
            ForEach(ClipSortOrder.allCases) { Text($0.displayName).tag($0) }
        }
        .pickerStyle(.inline)
    }

    @ViewBuilder
    private var actions: some View {
        Button("Select Clips") { controller.isSelectionMode = true }
        Menu("Clear Unpinned Clips") {
            Button("Older Than 7 Days") { controller.clearUnpinnedHistory(olderThanDays: 7) }
            Button("Older Than 30 Days") { controller.clearUnpinnedHistory(olderThanDays: 30) }
            Divider()
            Button("All of Them", role: .destructive) { controller.clearUnpinnedHistory() }
        }
    }
}

/// Quiet reminder of the plan. Only shown in builds that sell licenses.
struct PlanNote: View {
    let controller: PastabilityController
    @Environment(\.slipTone) private var tone

    var body: some View {
        switch controller.plan {
        case .unrestricted, .pro:
            EmptyView()
        case .trial(let days):
            Button(days == 1 ? "Last day" : "\(days) days left") { controller.showPlan() }
                .buttonStyle(.slip(size: .small))
                .help("Your Pro trial")
        case .free:
            Button("Get Pro") { controller.showPlan() }.buttonStyle(.slip(size: .small))
        }
    }
}
