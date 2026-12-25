import AppKit
import PastabilityCore
import SwiftUI
import UniformTypeIdentifiers

/// The shelf: closed, it is part of the notch. Open, the notch stretches into a gallery of everything you copied.
struct ShelfView: View {
    @Bindable var controller: PastabilityController
    let onRequestExpand: (Bool) -> Void
    let onRequestCollapse: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool

    private let tone = SlipTone.ink
    private var anim: Animation? { reduceMotion ? nil : Motion.glide }
    private var layout: ShelfLayout { controller.shelfLayout }
    private var isOpen: Bool { controller.islandIsExpanded }

    private var openHeight: CGFloat { controller.shelfOpenHeight }
    private var trayHeight: CGFloat { controller.shelfTrayHeight }

    var body: some View {
        let tab = closedShape
        let x = isOpen ? layout.shelfX : tab.minX
        let width = isOpen ? layout.shelfWidth : tab.width
        let height = isOpen ? openHeight : tab.height
        let radius: CGFloat = isOpen ? 26 : 11
        let outline = ShelfShape(minX: x, width: width, height: height, shoulder: isOpen ? 11 : 6, radius: radius)

        ZStack(alignment: .topLeading) {
            outline.fill(.black)
                .shadow(color: .black.opacity(isOpen ? 0.5 : 0), radius: 14, y: 7)
            ZStack(alignment: .top) {
                if isOpen {
                    openShelf
                        .frame(width: layout.shelfWidth, height: openHeight, alignment: .top)
                        .transition(reduceMotion ? .opacity : .softFocus)
                } else {
                    closedTab.transition(.opacity)
                }
            }
            .frame(width: width, height: height, alignment: .top)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous))
            .offset(x: x)
        }
        .frame(width: layout.windowSize.width, height: layout.windowSize.height, alignment: .topLeading)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : (isOpen ? Motion.unfold : Motion.fold), value: isOpen)
        .animation(reduceMotion ? nil : Motion.unfold, value: openHeight)
        .animation(reduceMotion ? nil : Motion.unfold, value: closedShape)
        .environment(\.slipTone, tone)
        .fontDesign(.rounded)
        .symbolRenderingMode(.monochrome)
        .preferredColorScheme(.dark)
        .background { if isOpen { keyCommands } }
    }

    // MARK: Closed

    /// What just happened, shown for a moment beside the notch.
    private var news: (label: String, symbol: String, isBusy: Bool)? {
        switch controller.activityState {
        case .idle: nil
        case .processing(let label, let symbol): (label, symbol, true)
        case .completed(let label, let symbol): (label, symbol, false)
        }
    }

    private var closedShape: CGRect {
        var tab = layout.tab
        guard let news, !isOpen else { return tab }
        // SF Rounded at 11.5 points averages a little under 6.5 points per letter.
        let extra = min(CGFloat(news.label.count) * 6.4 + 14, 190)
        tab.size.width += extra
        // Beside another notch app, there is only room on the far side.
        if layout.isBeside { tab.origin.x -= extra }
        return tab
    }

    private var closedTab: some View {
        let still = reduceMotion
        return Button { onRequestExpand(true) } label: {
            HStack(spacing: 0) {
                AppMark(size: 23)
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: controller.newlyCapturedID) { mark, hop in
                        mark.offset(y: still ? 0 : -hop * 3).rotationEffect(.degrees(still ? 0 : hop * -11)).scaleEffect(still ? 1 : 1 + hop * 0.16)
                    } keyframes: { _ in
                        SpringKeyframe(1, duration: 0.15, spring: .snappy)
                        SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                    }
                    .frame(width: ShelfLayout.ear)
                if !layout.isBeside { Color.clear.frame(width: layout.notchWidth) }
                HStack(spacing: 5) {
                    if let news {
                        Text(news.label).foregroundStyle(tone.text).transition(.opacity)
                    }
                    closedStatus
                }
                .font(.system(size: 11.5, weight: .bold))
                .lineLimit(1)
                .fixedSize()
                .padding(.trailing, 11)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(width: closedShape.width, height: layout.barHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Pastability (⌃⌘V)")
        .accessibilityLabel("Open Pastability")
    }

    @ViewBuilder
    private var closedStatus: some View {
        if let news {
            if news.isBusy {
                ProgressView().controlSize(.mini).scaleEffect(0.8).frame(width: 14, height: 14)
            } else {
                Image(systemName: news.symbol).foregroundStyle(Brand.orange).frame(width: 16)
            }
        } else if !controller.pasteQueue.isEmpty {
            Text("\(controller.pasteQueue.count)")
                .monospacedDigit()
                .foregroundStyle(Brand.ink)
                .frame(minWidth: 17, minHeight: 17)
                .background(Brand.orange, in: Circle())
                .accessibilityLabel("\(controller.pasteQueue.count) queued")
        } else if controller.isPaused {
            Image(systemName: "pause.fill").foregroundStyle(tone.secondary).accessibilityLabel("Paused")
        } else if !layout.isBeside {
            Text(controller.items.count > 999 ? "999" : "\(controller.items.count)")
                .monospacedDigit().foregroundStyle(tone.secondary)
                .accessibilityLabel("\(controller.items.count) clips")
        }
    }

    // MARK: Open

    private var openShelf: some View {
        let matches = controller.shelfMatches
        return VStack(spacing: 0) {
            topBar(count: matches.count).frame(height: layout.barHeight)
            if let panel = controller.shelfPanel {
                ShelfPanelView(panel: panel, controller: controller, matches: matches)
                    .transition(.opacity)
            } else {
                filterBar.frame(height: 28).padding(.top, 8).padding(.bottom, 10)
                gallery(matches).frame(height: ShelfLayout.galleryHeight)
                FloatingTray(controller: controller, isCompact: true)
                    .frame(height: trayHeight + 16, alignment: .top)
                    .padding(.top, trayHeight > 0 ? 10 : 0)
            }
        }
        .overlay {
            if let drag = controller.incomingDrag {
                DropPanels(controller: controller, hasFiles: drag.hasFiles)
                    .padding(.top, layout.barHeight + 8)
                    .padding([.horizontal, .bottom], 16)
                    .background(.black)
                    .transition(.opacity)
            }
        }
        .animation(anim, value: controller.shelfPanel)
        .animation(anim, value: controller.incomingDrag)
    }

    /// Search and tools, on either side of the camera.
    private func topBar(count: Int) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                AppMark(size: 24)
                if controller.shelfPanel == nil {
                    SearchField(
                        prompt: controller.islandTab == .snippets ? "Search snippets" : (count == 1 ? "Search 1 clip" : "Search \(count) clips"),
                        text: $controller.searchQuery, focus: $searchFocused, onSubmit: pasteActive, height: 25
                    )
                    .frame(maxWidth: 220)
                    .task(id: controller.shelfTypingRequest) {
                        if controller.shelfTypingRequest != nil { searchFocused = true }
                    }
                } else {
                    Button {
                        withAnimation(anim) { controller.closeShelfPanel() }
                    } label: {
                        Label("All Clips", systemImage: "chevron.left")
                    }
                    .buttonStyle(.slip(size: .small))
                    .help("Back (Esc)")
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: layout.notchWidth)
            HStack(spacing: 1) {
                Spacer(minLength: 0)
                SlipIconButton(symbol: "square.and.pencil", label: "New Note", size: 27) { open { controller.showingQuickNoteComposer = true } }
                SlipIconButton(symbol: "text.viewfinder", label: "Copy Text from Screen", shortcut: "⌃⌘T", size: 27) { controller.triggerInteractiveScreenOCR() }
                SlipIconButton(symbol: "folder.badge.plus", label: "Add Files", size: 27) { controller.openFilePickerAndStage() }
                SlipIconButton(symbol: "square.grid.2x2", label: "Open Studio", shortcut: "⌃⌘G", size: 27) {
                    // Open first. Closing the shelf hands focus back only when no window of ours needs it.
                    controller.onToggleFullGallery?()
                    onRequestCollapse()
                }
                SlipIconButton(symbol: "gearshape", label: "Settings", shortcut: "⌘,", size: 27) {
                    controller.onOpenPreferences?()
                    onRequestCollapse()
                }
                SlipIconButton(
                    symbol: controller.islandPinnedOpen ? "pin.fill" : "pin",
                    label: controller.islandPinnedOpen ? "Let the Shelf Close" : "Keep the Shelf Open",
                    isOn: controller.islandPinnedOpen, size: 27
                ) { withAnimation(anim) { controller.islandPinnedOpen.toggle() } }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 3)
    }

    // MARK: Filters

    private var filterBar: some View {
        let kinds = Dictionary(grouping: controller.items, by: \.kind).mapValues(\.count)
        let showsClips = controller.islandTab == .history
        return HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ShelfChip(title: "All", count: controller.items.count, isOn: showsClips && controller.selectedFilter == nil && !controller.pinnedOnly) { show {} }
                    ShelfChip(title: "Pinned", count: controller.items.count(where: \.isPinned), isOn: showsClips && controller.pinnedOnly) {
                        show { controller.pinnedOnly = true }
                    }
                    ShelfChip(title: "Snippets", count: controller.snippets.count, isOn: !showsClips) {
                        withAnimation(anim) { controller.islandTab = .snippets }
                    }
                    ForEach(ClipKind.allCases.filter { kinds[$0] != nil || controller.selectedFilter == $0 }) { kind in
                        ShelfChip(title: kind.displayName, count: kinds[kind] ?? 0, isOn: showsClips && controller.selectedFilter == kind) {
                            show { controller.selectedFilter = kind }
                        }
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 20)
            }
            .scrollIndicators(.never)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.95), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))

            if showsClips {
                workspaceMenu
                Menu { ViewOptionsMenu(controller: controller) } label: {
                    SlipIcon(symbol: "line.3.horizontal.decrease", isOn: controller.dateRange != .allTime, size: 27)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Dates, sorting and selection")
                .accessibilityLabel("View Options")
            } else {
                Button { open { controller.showingNewSnippetComposer = true } } label: { Label("New Snippet", systemImage: "plus") }
                    .buttonStyle(.slip(.primary, size: .small))
            }
        }
        .padding(.trailing, 16)
    }

    private func show(_ change: () -> Void) {
        withAnimation(anim) {
            controller.islandTab = .history
            controller.selectedFilter = nil
            controller.pinnedOnly = false
            change()
        }
    }

    private var workspaceMenu: some View {
        Menu {
            Picker("Workspace", selection: $controller.activeWorkspaceID) {
                Text("All Workspaces").tag(UUID?.none)
                ForEach(controller.workspaces) { Text($0.name).tag(UUID?.some($0.id)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("New Workspace…") { open { controller.showingNewWorkspaceComposer = true } }
            if let active = controller.activeWorkspace {
                Button("Remove “\(active.name)”") { withAnimation(anim) { controller.deleteWorkspace(active) } }
            }
        } label: {
            // Quiet until a workspace is chosen, then it says which one.
            if let active = controller.activeWorkspace {
                HStack(spacing: 6) {
                    Circle().fill(Color.workspace(active.accentHex)).frame(width: 8, height: 8)
                    Text(active.name).font(.system(size: 12, weight: .bold)).foregroundStyle(tone.text)
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(tone.fillHover, in: Capsule())
            } else {
                SlipIcon(symbol: "square.stack.3d.up", size: 27)
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Workspace")
        .accessibilityLabel("Workspace: \(controller.activeWorkspace?.name ?? "All")")
    }

    // MARK: Gallery

    @ViewBuilder
    private func gallery(_ matches: [SearchMatch]) -> some View {
        if controller.islandTab == .snippets {
            snippetGallery
        } else if matches.isEmpty {
            NoClipsNote(controller: controller).frame(maxHeight: .infinity)
        } else {
            clipGallery(matches)
        }
    }

    private func clipGallery(_ matches: [SearchMatch]) -> some View {
        let activeID = controller.activeMatch(in: matches)?.item.id
        let numbers = Dictionary(uniqueKeysWithValues: controller.settings.quickPasteEnabled
            ? controller.quickPasteItems.enumerated().map { ($1.id, $0 + 1) } : [])
        let sections = controller.shelfSections(of: matches)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 22) {
                    ForEach(sections) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(section: section, width: CGFloat(section.matches.count) * (ShelfCard.size.width + 12) - 12)
                            LazyHStack(spacing: 12) {
                                ForEach(section.matches, id: \.item.id) { match in
                                    card(match, isActive: match.item.id == activeID, number: numbers[match.item.id])
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 4)
                .animation(anim, value: matches.map(\.item.id))
            }
            .scrollIndicators(.never)
            .scrollClipDisabled()
            .onChange(of: controller.selectedItemID) { _, id in
                if let id { withAnimation(anim) { proxy.scrollTo(id) } }
            }
            .onChange(of: controller.newlyCapturedID) { _, id in
                if let id { withAnimation(anim) { proxy.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private func card(_ match: SearchMatch, isActive: Bool, number: Int?) -> some View {
        let still = reduceMotion
        return ShelfCard(
            match: match, controller: controller, isActive: isActive, quickNumber: number,
            onOpen: {
                // Looking needs no typing, so the app you are in keeps the keyboard.
                withAnimation(anim) {
                    controller.select(match.item)
                    controller.shelfDetailOpen = true
                }
            },
            onTransform: { openTransform(match.item) },
            onEdit: { open { controller.beginEditing(match.item) } }
        )
        .id(match.item.id)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content
                .scaleEffect(still || phase.isIdentity ? 1 : 0.9)
                .blur(radius: still || phase.isIdentity ? 0 : 3)
                .opacity(phase.isIdentity ? 1 : 0.55)
        }
    }

    private var snippetGallery: some View {
        let snippets = controller.filteredSnippets
        return Group {
            if snippets.isEmpty {
                EmptyNote(
                    title: controller.searchQuery.isEmpty ? "No snippets yet" : "No snippets match “\(controller.searchQuery)”",
                    message: "Save text you type often, then paste it from here."
                ) {
                    Button("New Snippet") { open { controller.showingNewSnippetComposer = true } }.buttonStyle(.slip(.primary))
                }
                .frame(maxHeight: .infinity)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(snippets) { SnippetCard(snippet: $0, controller: controller).transition(.scale(scale: 0.7).combined(with: .opacity)) }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 26)
                    .padding(.bottom, 4)
                    .animation(anim, value: snippets.map(\.id))
                }
                .scrollIndicators(.never)
                .scrollClipDisabled()
            }
        }
    }

    // MARK: Behavior

    /// Opens something that needs typing or more room.
    private func open(_ change: () -> Void) {
        onRequestExpand(true)
        withAnimation(anim) { change() }
    }

    private func openTransform(_ item: ClipItem) {
        open {
            controller.select(item)
            controller.transformSurface = .island
        }
    }

    private func pasteActive() {
        if controller.islandTab == .snippets {
            if let first = controller.filteredSnippets.first { controller.useSnippet(first) }
        } else if let item = controller.activeMatch(in: controller.shelfMatches)?.item {
            controller.pasteItem(item)
        }
    }

    private var keyCommands: some View {
        ZStack {
            if controller.shelfPanel != .transform {
                ClipKeyCommands(controller: controller, matches: { controller.shelfMatches }) {
                    if let item = controller.activeMatch(in: controller.shelfMatches)?.item { openTransform(item) }
                }
                KeyCommands {
                    // Left and right move the cursor while there is text to move it through.
                    if controller.searchQuery.isEmpty, !controller.isComposing {
                        Button("") { move(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                        Button("") { move(1) }.keyboardShortcut(.rightArrow, modifiers: [])
                        Button("") {
                            guard !controller.shelfMatches.isEmpty, controller.islandTab == .history else { return }
                            withAnimation(anim) {
                                if controller.shelfDetailOpen { controller.closeShelfPanel() } else { controller.shelfDetailOpen = true }
                            }
                        }
                        .keyboardShortcut(.space, modifiers: [])
                    }
                    if !searchFocused, !controller.isComposing {
                        Button("", action: pasteActive).keyboardShortcut(.return, modifiers: [])
                    }
                    Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: .command)
                    Button("", action: dismissTopmost).keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
    }

    private func move(_ delta: Int) {
        withAnimation(anim) { controller.moveSelection(by: delta, in: controller.shelfMatches) }
    }

    /// Esc backs out one step at a time.
    private func dismissTopmost() {
        withAnimation(anim) {
            if controller.shelfPanel != nil {
                controller.closeShelfPanel()
            } else if controller.isSelectionMode {
                controller.clearSelection()
            } else if !controller.searchQuery.isEmpty {
                controller.searchQuery = ""
            } else {
                onRequestCollapse()
            }
        }
    }
}

/// The day, held at the left edge while its cards scroll under it.
private struct SectionTitle: View {
    let section: ShelfSection
    let width: CGFloat
    @Environment(\.slipTone) private var tone

    var body: some View {
        HStack(spacing: 6) {
            Text(section.title).foregroundStyle(tone.text)
            if let detail = section.detail { Text(detail).foregroundStyle(tone.tertiary) }
        }
        .font(.system(size: 12, weight: .bold))
        .fixedSize()
        .frame(height: 16)
        .visualEffect { [width] content, geometry in
            let hidden = 18 - geometry.frame(in: .scrollView).minX
            return content.offset(x: max(0, min(hidden, width - geometry.size.width)))
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// A category with its count. The paper highlight glides from chip to chip.
struct ShelfChip: View {
    let title: String
    let count: Int
    let isOn: Bool
    let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title).foregroundStyle(isOn ? Brand.ink : tone.text)
                Text("\(count)").monospacedDigit().foregroundStyle(isOn ? SlipTone.paper.secondary : tone.tertiary)
            }
            .font(.system(size: 12, weight: .bold))
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(isOn ? Brand.paper : (hover.isOn ? tone.fillHover : tone.fill), in: Capsule())
            .overlay(Capsule().strokeBorder(isOn ? .clear : tone.hairline))
            .contentShape(Capsule())
        }
        .buttonStyle(DipButtonStyle(depth: 0.92))
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .accessibilityLabel("\(title), \(count)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Panels that fill the shelf

private struct ShelfPanelView: View {
    let panel: ShelfPanel
    @Bindable var controller: PastabilityController
    let matches: [SearchMatch]

    var body: some View {
        let item = controller.activeMatch(in: matches)?.item
        Group {
            switch panel {
            case .transform:
                if let item { TransformView(item: item, controller: controller) { controller.closeShelfPanel() } }
            case .edit:
                if let item {
                    ClipEditor(item: item, controller: controller)
                        .padding(16)
                        .environment(\.slipTone, .paper)
                        .environment(\.colorScheme, .light)
                        .background { SlipBackground(tone: .paper, radius: 16, fold: 28, peel: item.isPinned ? 1 : 0, copyOffset: 1) }
                        .padding(.init(top: 14, leading: 22, bottom: 20, trailing: 18))
                }
            case .detail:
                if let item { ShelfDetail(item: item, controller: controller) }
            case .note: NoteComposer(controller: controller).frame(maxWidth: 520)
            case .workspace: WorkspaceComposer(controller: controller).frame(maxWidth: 520)
            case .snippet: SnippetComposer(controller: controller).frame(maxWidth: 520)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One clip at full size, with everything you can do to it.
private struct ShelfDetail: View {
    let item: ClipItem
    @Bindable var controller: PastabilityController
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            ClipPaper(item: item, controller: controller, showsCopy: true)
            VStack(alignment: .leading, spacing: 14) {
                Text(item.displayTitle(concealed: controller.isConcealed(item)))
                    .font(.system(size: 16, weight: .heavy)).foregroundStyle(tone.text).lineLimit(3)
                ClipFacts(item: item)
                TagEditor(item: item, controller: controller)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    SlipIconButton(symbol: "wand.and.stars", label: "Transform", shortcut: "⌘K", size: 32) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.transformSurface = .island }
                    }
                    SlipIconButton(symbol: "pencil", label: "Edit", size: 32) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.beginEditing(item) }
                    }
                    SlipIconButton(symbol: item.isPinned ? "pin.slash" : "pin", label: item.isPinned ? "Unpin" : "Pin", shortcut: "⌘P", size: 32) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.togglePin(item) }
                    }
                    if !item.textContent.isEmpty {
                        SlipIconButton(symbol: "qrcode", label: "QR Code", isOn: controller.qrPreviewClipID == item.id, size: 32) {
                            withAnimation(reduceMotion ? nil : Motion.glide) {
                                controller.qrPreviewClipID = controller.qrPreviewClipID == item.id ? nil : item.id
                            }
                        }
                    }
                    Spacer()
                    SlipIconButton(symbol: "trash", label: "Delete", shortcut: "⌘⌫", isDanger: true, size: 32) {
                        withAnimation(reduceMotion ? nil : Motion.glide) {
                            controller.closeShelfPanel()
                            controller.deleteItem(item)
                        }
                    }
                }
                HStack(spacing: 8) {
                    Button { controller.pasteItem(item) } label: { Label("Paste", systemImage: "arrow.turn.down.left") }
                        .buttonStyle(.slip(.primary, size: .large, fillsWidth: true))
                    CopyButton(isCopied: controller.recentlyCopiedID == item.id, size: .large, fillsWidth: true) { controller.copyBackItem(item) }
                }
            }
            .frame(width: 236)
        }
        .padding(.init(top: 16, leading: 22, bottom: 20, trailing: 20))
    }
}

// MARK: - Dropping files

/// Three comic panels: keep the files, zip them, or send them with AirDrop.
struct DropPanels: View {
    let controller: PastabilityController
    let hasFiles: Bool

    var body: some View {
        GeometryReader { geometry in
            let gutter: CGFloat = -8
            let wide = (geometry.size.width - gutter * 2) * 0.44
            let narrow = (geometry.size.width - gutter * 2 - wide) / 2
            HStack(spacing: gutter) {
                DropPanel(
                    title: hasFiles ? "Keep here" : "Drop to keep", detail: hasFiles ? "Drag it back out any time" : "Text, links and images",
                    symbol: "tray.and.arrow.down.fill", action: .keep, shape: ComicPanel(slantsLeft: false, slantsRight: hasFiles), controller: controller
                )
                .frame(width: hasFiles ? wide : geometry.size.width)
                if hasFiles {
                    DropPanel(
                        title: "Make a ZIP", detail: "Saved to your Desktop",
                        symbol: "doc.zipper", action: .zip, shape: ComicPanel(slantsLeft: true, slantsRight: true), controller: controller
                    )
                    .frame(width: narrow)
                    DropPanel(
                        title: "AirDrop", detail: "Send to a device nearby",
                        symbol: "dot.radiowaves.left.and.right", action: .airDrop, shape: ComicPanel(slantsLeft: true, slantsRight: false), controller: controller
                    )
                    .frame(width: narrow)
                }
            }
        }
    }
}

private struct DropPanel: View {
    let title: String
    let detail: String
    let symbol: String
    let action: DropAction
    let shape: ComicPanel
    let controller: PastabilityController

    /// Reuses the hover flag: true while something is held over this panel.
    @StateObject private var target = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isOn = target.isOn
        let tone: SlipTone = isOn ? .paper : .ink
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(isOn ? Brand.ink : Brand.orange)
                .scaleEffect(isOn && !reduceMotion ? 1.18 : 1)
                .padding(.bottom, 5)
            Text(title).font(.system(size: 16, weight: .heavy)).foregroundStyle(tone.text)
            Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(isOn ? Brand.ink : tone.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                shape.fill(Brand.cobalt).offset(x: isOn ? -5 : 0, y: isOn ? -5 : 0).opacity(isOn ? 1 : 0)
                shape.stroke(Brand.ink, lineWidth: 5)
                shape.fill(isOn ? Brand.orange : tone.surface)
                Halftone(color: isOn ? Brand.paper.opacity(0.4) : Brand.cobalt.opacity(0.5), spacing: 9, largest: 3.4).clipShape(shape)
            }
        }
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .url, .image, .plainText], isTargeted: $target.isOn) { _ in
            // Read the drag's own pasteboard: it holds every file at once, in order.
            let accepted = controller.acceptDrop(from: controller.dragPasteboard, action: action)
            controller.incomingDrag = nil
            return accepted
        }
        .animation(reduceMotion ? nil : Motion.peel, value: isOn)
        .accessibilityLabel(title)
    }
}

/// What Pastability is doing right now, or a quiet summary when it is idle.
struct StatusLine: View {
    let controller: PastabilityController
    let idle: String
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            switch controller.activityState {
            case .processing(let label, _):
                ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: 11, height: 11)
                Text(label).foregroundStyle(tone.secondary)
            case .completed(let label, _):
                Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(tone.success)
                Text(label).foregroundStyle(tone.secondary)
            case .idle:
                Text(controller.isPaused ? "Paused" : idle).foregroundStyle(tone.tertiary)
            }
        }
        .font(.system(size: 11.5))
        .lineLimit(1)
        .animation(reduceMotion ? nil : Motion.snap, value: controller.activityState)
    }
}
