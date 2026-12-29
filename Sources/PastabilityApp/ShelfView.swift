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
        case .processing(let label, let symbol): (TabWords.fitted(label, to: layout.longestWords), symbol, true)
        case .completed(let label, let symbol): (TabWords.fitted(label, to: layout.longestWords), symbol, false)
        }
    }

    private var closedShape: CGRect {
        guard let news, !isOpen else { return controller.closedTab }
        return layout.tab(saying: news.label)
    }

    private var closedTab: some View {
        let still = reduceMotion
        let width = closedShape.width
        // Beside another notch app, the logo has the tab to itself until there is something to say.
        let isLogoOnly = layout.isBeside && news == nil && !controller.hasTabBadge
        return Button { onRequestExpand(true) } label: {
            HStack(spacing: 0) {
                AppMark(size: 23)
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: controller.newlyCapturedID) { mark, hop in
                        mark.offset(y: still ? 0 : -hop * 3).rotationEffect(.degrees(still ? 0 : hop * -11)).scaleEffect(still ? 1 : 1 + hop * 0.16)
                    } keyframes: { _ in
                        SpringKeyframe(1, duration: 0.15, spring: .snappy)
                        SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                    }
                    .frame(width: isLogoOnly ? width : ShelfLayout.ear)
                if !layout.isBeside { Color.clear.frame(width: layout.notchWidth) }
                if !isLogoOnly {
                    HStack(spacing: 5) {
                        if let news {
                            Text(news.label).foregroundStyle(tone.text).transition(.opacity)
                        }
                        closedStatus
                    }
                    .font(.system(size: TabWords.size, weight: .bold))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.trailing, 11)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            // The logo keeps its place while the tab is still growing.
            .frame(width: width, height: layout.barHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(controller.tip("Pastability", .shelf))
        .accessibilityLabel("Open Pastability")
    }

    @ViewBuilder
    private var closedStatus: some View {
        if let news {
            if news.isBusy {
                ProgressView().controlSize(.mini).scaleEffect(0.8).frame(width: 14, height: 14)
            } else {
                Image(systemName: news.symbol).foregroundStyle(Brand.orangeOnInk).frame(width: 16)
            }
        } else if !controller.pasteQueue.isEmpty {
            Text("\(controller.pasteQueue.count)")
                .monospacedDigit()
                .foregroundStyle(Brand.onOrange)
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
            topBar.frame(height: layout.barHeight)
            if let panel = controller.shelfPanel {
                ShelfPanelView(panel: panel, controller: controller, matches: matches)
                    .transition(.opacity)
            } else {
                galleryBar.frame(height: 26).padding(.top, 8).padding(.bottom, 6)
                if controller.showsColorWall {
                    colorGallery(matches).padding(.bottom, 14)
                        .overlay(alignment: .bottom) { FloatingTray(controller: controller, isCompact: true).padding(.bottom, 74) }
                } else {
                    Group {
                        if controller.showsColorGallery {
                            colorGallery(matches).frame(height: ShelfLayout.stageHeight + 36)
                        } else {
                            stage(matches).frame(height: ShelfLayout.stageHeight)
                        }
                    }
                    FloatingTray(controller: controller, isCompact: true)
                        .frame(height: trayHeight + 12, alignment: .top)
                        .padding(.top, trayHeight > 0 ? 8 : 0)
                }
            }
        }
        .background(alignment: .bottom) { print }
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
        .onChange(of: controller.searchQuery) { _, query in
            // Searching looks through clips, so leave the overview.
            if !query.isEmpty { controller.shelfShowsGalleries = false }
            controller.selectedItemID = nil
        }
        .onChange(of: controller.newlyCapturedID) { _, id in
            // Something new takes the middle.
            if let id, controller.shelfPanel == nil { withAnimation(anim) { controller.selectedItemID = id } }
        }
    }

    /// Comic dots at the foot of the shelf, in the ink of the open gallery. Changing galleries sends lines across the page.
    private var print: some View {
        let isPlain = controller.shelfPanel == nil && !controller.showsColorWall
        return ZStack {
            if isPlain {
                ShelfPrint(color: controller.galleryInk, strength: Theme.shared.look.dots).transition(.opacity)
                ActionBurst(color: controller.galleryInk.opacity(0.5)).id(controller.shelfShowsGalleries ? .new : controller.gallery)
            }
        }
        .animation(anim, value: controller.gallery)
        .allowsHitTesting(false)
    }

    private func colorGallery(_ matches: [SearchMatch]) -> some View {
        ColorGallery(controller: controller, surface: .island) {
            stage(matches).padding(.horizontal, -16)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
    }

    private var searchPrompt: String {
        if controller.islandTab == .snippets { return "Search snippets" }
        return controller.showsColorWall ? "Teal, PB-0427 or #E87E24" : "Search"
    }

    /// Search and tools, on either side of the camera.
    private var topBar: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                AppMark(size: 24)
                if controller.shelfPanel == nil {
                    SearchField(
                        prompt: searchPrompt,
                        text: $controller.searchQuery, focus: $searchFocused, onSubmit: pasteActive, height: 25
                    )
                    .task(id: controller.shelfTypingRequest) {
                        if controller.shelfTypingRequest != nil { searchFocused = true }
                    }
                } else {
                    Button {
                        withAnimation(anim) { controller.closeShelfPanel() }
                    } label: {
                        Label("Back", systemImage: "chevron.left")
                    }
                    .buttonStyle(.slip(size: .small))
                    .help("Back (Esc)")
                    Spacer(minLength: 0)
                }
            }
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: layout.notchWidth)
            HStack(spacing: 2) {
                Spacer(minLength: 0)
                menu("plus", "Add") {
                    Button("New Note") { open { controller.showingQuickNoteComposer = true } }
                    Button("New Snippet") { open { controller.showingNewSnippetComposer = true } }
                    Button("New Gallery") { open { controller.openGallery(.new) } }
                    Button("New Color") { open { controller.gallery = .kind(.color); controller.mixColor(on: .island) } }
                    Divider()
                    Button(controller.tip("Copy Text from Screen", .screenText)) { controller.triggerInteractiveScreenOCR() }
                    Button(controller.tip("Pick a Color from Screen", .pickColor)) { controller.pickColorFromScreen(on: .island) }
                    Button("Add Files…") { controller.openFilePickerAndStage() }
                }
                SlipIconButton(symbol: "square.grid.2x2", label: "Open Studio", shortcut: controller.keys(for: .studio), size: 27) {
                    // Open first. Closing the shelf hands focus back only when no window of ours needs it.
                    controller.onToggleFullGallery?()
                    onRequestCollapse()
                }
                menu("ellipsis", "More", isOn: controller.islandPinnedOpen || controller.dateRange != .allTime) {
                    Toggle("Keep the Shelf Open", isOn: $controller.islandPinnedOpen)
                    Divider()
                    ViewOptionsMenu(controller: controller, isCompact: true)
                    Divider()
                    Button("Settings…") {
                        controller.onOpenPreferences?()
                        onRequestCollapse()
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 3)
    }

    private func menu(_ symbol: String, _ label: String, isOn: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        // A menu paints its label's symbol in its own color, so the symbol is drawn as a shape here.
        Menu(content: content) { SlipIcon(symbol: symbol, isOn: isOn, size: 27, isPainted: true) }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(label)
            .accessibilityLabel(label)
    }

    // MARK: Galleries

    private var galleryBar: some View {
        HStack(spacing: 6) {
            SlipIconButton(
                symbol: "rectangle.stack", label: controller.shelfShowsGalleries ? "Back to Clips" : "All Galleries",
                shortcut: "⌘G", isOn: controller.shelfShowsGalleries, size: 26, action: toggleGalleries
            )
            GalleryStrip(controller: controller) { gallery in withAnimation(anim) { controller.openGallery(gallery) } }
            // Keeps the names centered on the shelf.
            Color.clear.frame(width: 26)
        }
        .padding(.horizontal, 16)
    }

    private func toggleGalleries() {
        withAnimation(anim) { controller.toggleGalleries() }
    }

    /// A new gallery deals its cards out from the middle.
    @ViewBuilder
    private func stage(_ matches: [SearchMatch]) -> some View {
        if controller.shelfShowsGalleries {
            GalleryStage(controller: controller) { gallery in open { controller.openGallery(gallery) } }
        } else if controller.islandTab == .snippets {
            snippetStage
        } else if matches.isEmpty {
            NoClipsNote(controller: controller).frame(maxHeight: .infinity)
        } else {
            ClipStage(controller: controller, matches: matches, onTransform: openTransform, onEdit: { item in open { controller.beginEditing(item) } })
                .id(controller.gallery)
        }
    }

    @ViewBuilder
    private var snippetStage: some View {
        let snippets = controller.filteredSnippets
        if snippets.isEmpty {
            EmptyNote(
                doodle: .scissors,
                title: controller.searchQuery.isEmpty ? "No snippets yet" : "No snippets match “\(controller.searchQuery)”",
                message: "Save text you type often, then paste it from here."
            ) {
                Button("New Snippet") { open { controller.showingNewSnippetComposer = true } }.buttonStyle(.slip(.primary))
            }
            .frame(maxHeight: .infinity)
        } else {
            let center = Binding<UUID?>(
                get: { (snippets.first { $0.id == controller.selectedSnippetID } ?? snippets.first)?.id },
                set: { if let id = $0 { controller.selectedSnippetID = id } }
            )
            Stage(items: snippets, id: \.id, geometry: ShelfLayout.stage, center: center) { snippet in
                SnippetCard(snippet: snippet, controller: controller, isActive: snippet.id == center.wrappedValue)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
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
        if controller.showsColorWall { return controller.pastePickedColor() }
        if controller.shelfShowsGalleries {
            let gallery = controller.centeredGallery ?? .all
            return gallery == .new ? open { controller.openGallery(.new) } : withAnimation(anim) { controller.openGallery(gallery) }
        }
        if controller.islandTab == .snippets {
            let snippets = controller.filteredSnippets
            if let snippet = snippets.first(where: { $0.id == controller.selectedSnippetID }) ?? snippets.first { controller.useSnippet(snippet) }
        } else if let item = controller.shelfActive(in: controller.shelfMatches)?.item {
            controller.pasteItem(item, plainTextOnly: ReturnKey.wantsPlainText)
        }
    }

    private var keyCommands: some View {
        ZStack {
            if controller.shelfPanel != .transform {
                ClipKeyCommands(controller: controller, matches: { controller.shelfMatches }, isShelf: true) {
                    if let item = controller.shelfActive(in: controller.shelfMatches)?.item { openTransform(item) }
                }
                KeyCommands {
                    // Left and right move the cursor while there is text to move it through.
                    if controller.searchQuery.isEmpty, !controller.isComposing {
                        Button("") { move(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                        Button("") { move(1) }.keyboardShortcut(.rightArrow, modifiers: [])
                        Button("") {
                            if controller.shelfShowsGalleries { return pasteActive() }
                            if controller.showsColorWall { return controller.copyPickedColor() }
                            guard !controller.shelfMatches.isEmpty, controller.islandTab == .history else { return }
                            withAnimation(anim) {
                                if controller.shelfDetailOpen { controller.closeShelfPanel() } else { controller.shelfDetailOpen = true }
                            }
                        }
                        .keyboardShortcut(.space, modifiers: [])
                    }
                    // The search field sends Return itself. In the overview it is always empty and may still hold the cursor.
                    if controller.shelfShowsGalleries || !searchFocused, !controller.isComposing {
                        Button("", action: pasteActive).keyboardShortcut(.return, modifiers: [])
                    }
                    if controller.showsColorWall { WallKeys(controller: controller) }
                    Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: .command)
                    Button("", action: toggleGalleries).keyboardShortcut("g", modifiers: .command)
                    Button("") { controller.onOpenPreferences?(); onRequestCollapse() }.keyboardShortcut(",", modifiers: .command)
                    Button("", action: dismissTopmost).keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
    }

    private func move(_ delta: Int) {
        withAnimation(anim) { controller.moveShelf(by: delta) }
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
            } else if controller.shelfShowsGalleries {
                controller.shelfShowsGalleries = false
            } else if controller.gallery != .all {
                controller.gallery = .all
            } else {
                onRequestCollapse()
            }
        }
    }
}

/// Keys that only mean something on the color wall.
struct WallKeys: View {
    let controller: PastabilityController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let anim = reduceMotion ? nil : Motion.glide
        Button("") { withAnimation(anim) { controller.wall.zoom(by: 1.8) } }.keyboardShortcut("+", modifiers: .command)
        Button("") { withAnimation(anim) { controller.wall.zoom(by: 1.8) } }.keyboardShortcut("=", modifiers: .command)
        Button("") { withAnimation(anim) { controller.wall.zoom(by: 0.55) } }.keyboardShortcut("-", modifiers: .command)
        Button("") { withAnimation(anim) { controller.wall.showAll() } }.keyboardShortcut("0", modifiers: .command)
    }
}

// MARK: - Stages

/// The clips of one gallery, with the one Return pastes in the middle.
private struct ClipStage: View {
    @Bindable var controller: PastabilityController
    let matches: [SearchMatch]
    let onTransform: (ClipItem) -> Void
    let onEdit: (ClipItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let activeID = controller.shelfActive(in: matches)?.item.id
        let numbers = Dictionary(uniqueKeysWithValues: controller.quickPasteItems.enumerated().map { ($1.id, $0 + 1) })
        let center = Binding<UUID?>(get: { activeID }, set: { if let id = $0 { controller.selectedItemID = id } })
        Stage(items: matches, id: \.item.id, geometry: ShelfLayout.stage, center: center) { match in
            ShelfCard(
                match: match, controller: controller, isActive: match.item.id == activeID, quickKeys: numbers[match.item.id].flatMap(controller.quickKeys),
                onOpen: {
                    // Looking needs no typing, so the app you are in keeps the keyboard.
                    withAnimation(reduceMotion ? nil : Motion.glide) {
                        controller.select(match.item)
                        controller.shelfDetailOpen = true
                    }
                },
                onTransform: { onTransform(match.item) },
                onEdit: { onEdit(match.item) }
            )
            .transition(.scale(scale: 0.7).combined(with: .opacity))
        }
    }
}

/// Every gallery as a stack. The last one adds another.
private struct GalleryStage: View {
    @Bindable var controller: PastabilityController
    let onOpen: (ClipGallery) -> Void

    var body: some View {
        let stacks = controller.galleries + [PastabilityController.newGallery]
        let center = Binding<ClipGallery?>(get: { controller.centeredGallery ?? .all }, set: { if let id = $0 { controller.centeredGallery = id } })
        Stage(items: stacks, id: \.id, geometry: ShelfLayout.stage, center: center) { gallery in
            GalleryStack(gallery: gallery, controller: controller, isCentered: gallery.id == center.wrappedValue) { onOpen(gallery.id) }
        }
    }
}

// MARK: - Panels that fill the shelf

private struct ShelfPanelView: View {
    let panel: ShelfPanel
    @Bindable var controller: PastabilityController
    let matches: [SearchMatch]

    var body: some View {
        let item = controller.shelfActive(in: matches)?.item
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
            case .color: ColorComposer(controller: controller).padding(.init(top: 12, leading: 26, bottom: 20, trailing: 26))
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
                    doodle: .stack, action: .keep, shape: ComicPanel(slantsLeft: false, slantsRight: hasFiles), controller: controller
                )
                .frame(width: hasFiles ? wide : geometry.size.width)
                if hasFiles {
                    DropPanel(
                        title: "Make a ZIP", detail: "Saved to your Desktop",
                        doodle: .box, action: .zip, shape: ComicPanel(slantsLeft: true, slantsRight: true), controller: controller
                    )
                    .frame(width: narrow)
                    DropPanel(
                        title: "AirDrop", detail: "Send to a device nearby",
                        doodle: .plane, action: .airDrop, shape: ComicPanel(slantsLeft: true, slantsRight: false), controller: controller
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
    let doodle: Doodle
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
            PerkyDoodle(doodle: doodle, size: 52, isHovered: isOn).padding(.bottom, 4)
            Text(title).font(.system(size: 16, weight: .heavy)).foregroundStyle(isOn ? Brand.onOrange : tone.text)
            Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(isOn ? Brand.onOrange : tone.secondary)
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
