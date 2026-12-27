import AppKit
import PastabilityCore
import SwiftUI

/// The full window: everything saved, with a sidebar to narrow it down and an inspector for one clip.
struct StudioView: View {
    @Bindable var controller: PastabilityController
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool

    private let tone = SlipTone.ink
    private var anim: Animation? { reduceMotion ? nil : Motion.glide }
    /// The Colors gallery is a wall here too.
    private var showsColors: Bool { controller.studioSection == .clips && controller.gallery == .kind(.color) }
    private var showsWall: Bool { showsColors && controller.wall.side != .copied }

    var body: some View {
        let matches = controller.studioSection == .clips ? controller.filteredMatches : []
        let active = controller.activeMatch(in: matches)

        HStack(spacing: 0) {
            StudioSidebar(controller: controller).frame(width: 212)
            Rectangle().fill(tone.hairline).frame(width: 1)
            VStack(spacing: 0) {
                toolbar(count: matches.count)
                HStack(spacing: 0) {
                    Group {
                        if showsColors {
                            ColorGallery(controller: controller, surface: .studio) {
                                section(matches: matches, active: active).padding(.horizontal, -18).frame(maxHeight: .infinity)
                            }
                            .padding(.init(top: 12, leading: 18, bottom: controller.wall.side == .copied ? 0 : 16, trailing: 18))
                        } else {
                            section(matches: matches, active: active)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .bottom) {
                        FloatingTray(controller: controller, isCompact: controller.inspectorOpen).padding(.bottom, showsWall ? 78 : 0)
                    }
                    if controller.inspectorOpen, !showsWall, controller.studioSection == .clips, let active {
                        Rectangle().fill(tone.hairline).frame(width: 1)
                        StudioInspector(item: active.item, controller: controller) { openTransform(active.item) }
                            .frame(width: 316)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }
        }
        .accessibilityHidden(controller.transformSurface == .studio || composesColor || controller.showingNewWorkspaceComposer)
        .overlay { transformOverlay(active?.item) }
        .overlay { colorOverlay }
        .overlay { galleryOverlay }
        .background(Color(hex: 0x0D0C0B))
        .ignoresSafeArea()
        .environment(\.slipTone, tone)
        .fontDesign(.rounded)
        .symbolRenderingMode(.monochrome)
        .preferredColorScheme(.dark)
        .background(keyCommands)
        .onAppear { searchFocused = true }
    }

    // MARK: Toolbar

    private var title: String {
        switch controller.studioSection {
        case .snippets: "Snippets"
        case .insights: "Insights"
        case .clips:
            controller.activeTagFilter.map { "#\($0)" }
                ?? controller.activeWorkspace?.name
                ?? controller.selectedFilter?.displayName
                ?? (controller.pinnedOnly ? "Pinned" : "All Clips")
        }
    }

    private func toolbar(count: Int) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 18, weight: .heavy)).foregroundStyle(tone.text).lineLimit(1)
                StatusLine(controller: controller, idle: idleStatus(count))
            }
            .frame(minWidth: 116, alignment: .leading)
            Spacer(minLength: 0)
            if controller.studioSection != .insights {
                SearchField(
                    prompt: showsWall ? "Teal, PB-0427 or #E87E24" : (controller.studioSection == .clips ? "Search clips" : "Search snippets"),
                    text: $controller.searchQuery, focus: $searchFocused, onSubmit: pasteActive
                )
                .frame(minWidth: 130, maxWidth: 270)
            }
            switch controller.studioSection {
            case .clips where showsWall:
                EmptyView()
            case .clips:
                SlipSegments(
                    options: GalleryViewMode.allCases.map { .init(value: $0, title: $0.title, symbol: $0.symbol) },
                    selection: $controller.viewMode, iconsOnly: true
                )
                HStack(spacing: 2) {
                    Menu { ViewOptionsMenu(controller: controller) } label: {
                        SlipIcon(symbol: "line.3.horizontal.decrease", isOn: controller.dateRange != .allTime, isPainted: true)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Dates, sorting and selection")
                    .accessibilityLabel("View Options")
                    SlipIconButton(symbol: "text.viewfinder", label: "Copy Text from Screen", shortcut: controller.keys(for: .screenText)) {
                        controller.triggerInteractiveScreenOCR()
                    }
                    SlipIconButton(symbol: "sidebar.right", label: "Details", shortcut: "⌘I", isOn: controller.inspectorOpen, action: toggleInspector)
                }
            case .snippets:
                Button {
                    withAnimation(anim) { controller.showingNewSnippetComposer = true }
                } label: {
                    Label("New Snippet", systemImage: "plus")
                }
                .buttonStyle(.slip(.primary))
            case .insights:
                EmptyView()
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func idleStatus(_ count: Int) -> String {
        switch controller.studioSection {
        case .clips where showsWall: "\(ColorAtlas.count.formatted()) on the wall, \(controller.colors.pins.count) of yours"
        case .clips: count == 1 ? "1 clip" : "\(count) clips"
        case .snippets: "\(controller.snippets.count) saved"
        case .insights: "Calculated on this Mac"
        }
    }

    // MARK: Content

    @ViewBuilder
    private func section(matches: [SearchMatch], active: SearchMatch?) -> some View {
        switch controller.studioSection {
        case .snippets:
            SnippetList(controller: controller).padding(.top, 14).frame(maxWidth: 720)
        case .insights:
            InsightsView(controller: controller)
        case .clips:
            if matches.isEmpty {
                NoClipsNote(controller: controller)
            } else if controller.viewMode == .coverFlow {
                carousel(matches, activeID: active?.item.id)
            } else {
                timeline(matches, activeID: active?.item.id)
            }
        }
    }

    private func slip(_ match: SearchMatch, activeID: UUID?, height: CGFloat) -> some View {
        ClipSlip(
            match: match, controller: controller, isActive: match.item.id == activeID, height: height,
            onTransform: { openTransform(match.item) },
            onEdit: { edit(match.item) }
        )
    }

    private func timeline(_ matches: [SearchMatch], activeID: UUID?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(controller.timelineSections(of: matches)) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(section.title)
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(tone.text)
                                .accessibilityAddTraits(.isHeader)
                            if controller.viewMode == .gallery {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 236, maximum: 360), spacing: 14)], spacing: 14) {
                                    ForEach(section.matches, id: \.item.id) { match in
                                        slip(match, activeID: activeID, height: 186)
                                            .id(match.item.id)
                                            .transition(.scale(scale: 0.95).combined(with: .opacity))
                                    }
                                }
                            } else {
                                LazyVStack(spacing: 2) {
                                    ForEach(section.matches, id: \.item.id) { match in
                                        ClipRow(
                                            match: match, controller: controller, isActive: match.item.id == activeID,
                                            onTransform: { openTransform(match.item) }, onEdit: { edit(match.item) }
                                        )
                                        .id(match.item.id)
                                        .transition(.opacity)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(18)
                .padding(.bottom, 56)
                .animation(anim, value: matches.map(\.item.id))
            }
            .onChange(of: controller.selectedItemID) { _, id in
                if let id { withAnimation(anim) { proxy.scrollTo(id) } }
            }
        }
    }

    private func carousel(_ matches: [SearchMatch], activeID: UUID?) -> some View {
        GeometryReader { room in
            let card = CGSize(width: min(360, room.size.width * 0.46), height: min(340, room.size.height - 90))
            let center = Binding<UUID?>(get: { activeID }, set: { if let id = $0 { controller.selectedItemID = id } })
            Stage(items: matches, id: \.item.id, geometry: StageGeometry(card: card, gap: 18), center: center) { match in
                slip(match, activeID: activeID, height: card.height)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .background(alignment: .bottom) { ShelfPrint(color: Brand.orange, strength: Theme.shared.look.dots).frame(height: 260) }
        // Cards leave at the edge of the row, not over the sidebar.
        .clipped()
    }

    /// A panel over the studio, with everything behind it dimmed. Clicking beside it closes it.
    @ViewBuilder
    private func panel(isOpen: Bool, size: CGSize, onClose: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        ZStack {
            if isOpen {
                Color.black.opacity(0.6)
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                content()
                    .frame(width: size.width, height: size.height > 0 ? size.height : nil)
                    .background {
                        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tone.surface)
                            .shadow(color: .black.opacity(0.6), radius: 30, y: 12)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(tone.hairline))
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .accessibilityAddTraits(.isModal)
            }
        }
    }

    private func transformOverlay(_ item: ClipItem?) -> some View {
        panel(isOpen: controller.transformSurface == .studio && item != nil, size: CGSize(width: 700, height: 470), onClose: closeTransform) {
            if let item { TransformView(item: item, controller: controller, onDismiss: closeTransform) }
        }
    }

    private var composesColor: Bool { controller.wall.draft != nil && controller.wall.draftSurface == .studio }

    private var colorOverlay: some View {
        panel(isOpen: composesColor, size: CGSize(width: 700, height: 372), onClose: { withAnimation(anim) { controller.wall.draft = nil } }) {
            ColorComposer(controller: controller).padding(26)
        }
    }

    private var galleryOverlay: some View {
        panel(
            isOpen: controller.showingNewWorkspaceComposer && !controller.islandIsExpanded, size: CGSize(width: 520, height: 0),
            onClose: { withAnimation(anim) { controller.showingNewWorkspaceComposer = false } }
        ) {
            WorkspaceComposer(controller: controller).padding(4)
        }
    }

    // MARK: Behavior

    private func openTransform(_ item: ClipItem) {
        controller.select(item)
        withAnimation(anim) { controller.transformSurface = .studio }
    }

    private func closeTransform() {
        withAnimation(anim) { controller.transformSurface = nil }
    }

    private func edit(_ item: ClipItem) {
        withAnimation(anim) {
            controller.beginEditing(item)
            controller.inspectorOpen = true
        }
    }

    private func toggleInspector() {
        withAnimation(anim) {
            controller.inspectorOpen.toggle()
            controller.isEditingSelectedClip = false
        }
    }

    private func pasteActive() {
        switch controller.studioSection {
        case .clips where showsWall:
            controller.pastePickedColor()
        case .clips:
            if let item = controller.activeMatch(in: controller.filteredMatches)?.item { controller.pasteItem(item, plainTextOnly: ReturnKey.wantsPlainText) }
        case .snippets:
            if let snippet = controller.filteredSnippets.first { controller.useSnippet(snippet) }
        case .insights:
            break
        }
    }

    private var keyCommands: some View {
        ZStack {
            if controller.transformSurface == nil {
                if controller.studioSection == .clips {
                    ClipKeyCommands(controller: controller, matches: { controller.filteredMatches }) {
                        withAnimation(anim) { controller.transformSurface = .studio }
                    }
                    KeyCommands {
                        // Left and right move the cursor while there is text to move it through.
                        if showsWall || controller.viewMode != .list, controller.searchQuery.isEmpty, !controller.isComposing {
                            Button("") { step(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                            Button("") { step(1) }.keyboardShortcut(.rightArrow, modifiers: [])
                        }
                        if showsWall { WallKeys(controller: controller) }
                        Button("") {
                            if !TextFocus.selectedAll() { withAnimation(anim) { controller.selectAllVisible() } }
                        }
                        .keyboardShortcut("a", modifiers: .command)
                        Button("", action: toggleInspector).keyboardShortcut("i", modifiers: .command)
                    }
                }
                KeyCommands {
                    // The search field sends Return itself.
                    if !searchFocused, !controller.isComposing, !composesColor {
                        Button("", action: pasteActive).keyboardShortcut(.return, modifiers: [])
                    }
                    Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: .command)
                    Button("", action: dismissTopmost).keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
    }

    private func step(_ delta: Int) {
        withAnimation(anim) {
            if showsWall { controller.stepColor(columns: delta) } else { controller.moveSelection(by: delta, in: controller.filteredMatches) }
        }
    }

    private func dismissTopmost() {
        withAnimation(anim) {
            if composesColor {
                controller.wall.draft = nil
            } else if controller.wall.isHoldingPin {
                controller.wall.isHoldingPin = false
            } else if controller.isEditingSelectedClip {
                controller.isEditingSelectedClip = false
            } else if controller.showingNewSnippetComposer || controller.showingNewWorkspaceComposer {
                controller.showingNewSnippetComposer = false
                controller.showingNewWorkspaceComposer = false
            } else if controller.isSelectionMode {
                controller.clearSelection()
            } else if controller.inspectorOpen {
                controller.inspectorOpen = false
            } else if !controller.searchQuery.isEmpty {
                controller.searchQuery = ""
            } else {
                onClose()
            }
        }
    }
}

// MARK: - Sidebar

private struct StudioSidebar: View {
    @Bindable var controller: PastabilityController
    @Namespace private var namespace
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsClips: Bool { controller.studioSection == .clips }

    private func show(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : Motion.glide) {
            controller.studioSection = .clips
            controller.selectedFilter = nil
            controller.pinnedOnly = false
            controller.activeTagFilter = nil
            controller.activeWorkspaceID = nil
            controller.isEditingSelectedClip = false
            change()
        }
    }

    private func open(_ id: ClipGallery) {
        switch id {
        case .snippets: withAnimation(reduceMotion ? nil : Motion.glide) { controller.studioSection = .snippets }
        case .all, .new: show {}
        case .pinned: show { controller.pinnedOnly = true }
        case .kind(let kind): show { controller.selectedFilter = kind }
        case .mine(let id): show { controller.activeWorkspaceID = id }
        }
    }

    private func isOpen(_ id: ClipGallery) -> Bool {
        if id == .snippets { return controller.studioSection == .snippets }
        return showsClips && controller.activeTagFilter == nil && controller.gallery == id
    }

    var body: some View {
        let galleries = controller.galleries
        let mine = galleries.filter { if case .mine = $0.id { true } else { false } }
        let built = galleries.filter { gallery in !mine.contains { $0.id == gallery.id } && (gallery.count > 0 || gallery.id == .all || gallery.id == .kind(.color) || gallery.id == .snippets || isOpen(gallery.id)) }

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 9) {
                        AppMark(size: 30)
                        Text("Pastability").font(.system(size: 16, weight: .heavy)).foregroundStyle(tone.text)
                    }
                    .padding(.leading, 5)
                    .padding(.bottom, 14)
                    ForEach(built) { row($0) }
                    SidebarRow(title: "Insights", symbol: "chart.bar", doodle: .bulb, count: nil, isOn: controller.studioSection == .insights, namespace: namespace) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.studioSection = .insights }
                    }

                    HStack {
                        heading("My galleries")
                        Spacer()
                        SlipIconButton(symbol: "plus", label: "New Gallery", size: 22) {
                            withAnimation(reduceMotion ? nil : Motion.glide) { controller.showingNewWorkspaceComposer = true }
                        }
                        .padding(.top, 12)
                    }
                    ForEach(mine) { gallery in
                        row(gallery).contextMenu { WorkspaceMenu(controller: controller, id: gallery.id) }
                    }

                    if !controller.allTags.isEmpty {
                        heading("Tags")
                        ForEach(controller.allTags, id: \.self) { tag in
                            SidebarRow(title: tag, symbol: "number", count: nil, isOn: showsClips && controller.activeTagFilter == tag, namespace: namespace) {
                                show { controller.activeTagFilter = tag }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 48)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)

            HStack {
                SlipIconButton(symbol: "gearshape", label: "Settings", shortcut: "⌘,") { controller.onOpenPreferences?() }
                Spacer()
                PlanNote(controller: controller)
            }
            .padding(10)
        }
        .background(Color(hex: 0x141312))
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(tone.tertiary)
            .padding(.leading, 8)
            .padding(.top, 16)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ gallery: GalleryInfo) -> some View {
        SidebarRow(
            title: gallery.id == .all ? "All Clips" : gallery.title, symbol: gallery.symbol, doodle: gallery.doodle, dot: gallery.dot, ink: gallery.ink,
            count: gallery.count, isOn: isOpen(gallery.id), namespace: namespace
        ) { open(gallery.id) }
    }
}

/// Another sticker or color for a gallery of yours, or the end of it.
struct WorkspaceMenu: View {
    let controller: PastabilityController
    let id: ClipGallery

    var body: some View {
        if case .mine(let id) = id, let workspace = controller.workspace(for: id) {
            Menu("Sticker") {
                ForEach(Doodle.choices, id: \.self) { doodle in
                    Button { controller.changeWorkspace(id) { $0.sticker = doodle.rawValue } } label: {
                        Label { Text(doodle.title) } icon: { Image(nsImage: doodle.image(size: 18)) }
                    }
                }
            }
            Menu("Color") {
                ForEach(WorkspaceComposer.inks, id: \.1) { name, hex in
                    Button(name) { controller.changeWorkspace(id) { $0.accentHex = hex } }
                }
            }
            Divider()
            Button("Remove “\(workspace.name)”") { controller.deleteWorkspace(workspace) }
        }
    }
}

private struct SidebarRow: View {
    let title: String
    let symbol: String
    var doodle: Doodle?
    var dot: Color?
    var ink: Color?
    let count: Int?
    let isOn: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.slipTone) private var tone

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Group {
                    if let doodle, Theme.shared.look.icons == .stickers {
                        PerkyDoodle(doodle: doodle, size: 21, edge: !isOn, isOn: isOn, isHovered: hover.isOn)
                    } else if let dot {
                        Circle().fill(dot).frame(width: 8, height: 8)
                    } else {
                        Image(systemName: symbol).font(.system(size: 12.5))
                    }
                }
                .frame(width: 21)
                Text(title).font(.system(size: 13, weight: isOn ? .bold : .medium)).lineLimit(1)
                Spacer(minLength: 4)
                if let count { Text("\(count)").font(.system(size: 11.5, weight: .semibold)).monospacedDigit().foregroundStyle(isOn ? SlipTone.paper.secondary : tone.tertiary) }
            }
            .foregroundStyle(isOn ? Brand.ink : tone.secondary)
            .padding(.horizontal, 7)
            .frame(height: 30)
            .background {
                if isOn {
                    GalleryLabel(ink: ink ?? Brand.orange)
                        .matchedGeometryEffect(id: "selection", in: namespace)
                } else if hover.isOn {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tone.fill)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.98))
        .onHover { hover.isOn = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - List row

private struct ClipRow: View {
    let match: SearchMatch
    let controller: PastabilityController
    let isActive: Bool
    let onTransform: () -> Void
    let onEdit: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: ClipItem { match.item }
    private var tone: SlipTone { isActive ? .paper : .ink }

    var body: some View {
        let concealed = controller.isConcealed(item)
        let isSelected = controller.selectedIDs.contains(item.id)
        let peel: CGFloat = item.isPinned ? 1 : 0

        HStack(spacing: 10) {
            if controller.isSelectionMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? tone.link : tone.tertiary)
                    .contentTransition(.symbolEffect(.replace))
            }
            thumbnail
            Text(tone.marked(concealed ? "Hidden secret" : (item.kind == .text ? item.previewLine : item.title), terms: match.highlightedTerms))
                .font(.system(size: 13))
                .foregroundStyle(concealed ? tone.tertiary : tone.text)
                .lineLimit(1)
            Spacer(minLength: 8)
            if isActive || hover.isOn, !controller.isSelectionMode {
                HStack(spacing: 2) {
                    SlipIconButton(symbol: "arrow.turn.down.left", label: "Paste", size: 26) { controller.pasteItem(item) }
                    SlipIconButton(
                        symbol: controller.recentlyCopiedID == item.id ? "checkmark" : "square.on.square", label: "Copy", size: 26
                    ) { controller.copyBackItem(item) }
                    SlipIconButton(symbol: "wand.and.stars", label: "Transform", size: 26, action: onTransform)
                }
            } else {
                Text(item.sourceAppName ?? "").foregroundStyle(tone.tertiary).lineLimit(1)
            }
            Text(ClipDate.short(item.createdAt))
                .foregroundStyle(tone.tertiary)
                .frame(width: 74, alignment: .trailing)
        }
        .font(.system(size: 12))
        .padding(.leading, 10)
        .padding(.trailing, 24)
        .frame(height: 42)
        .environment(\.slipTone, tone)
        .background {
            SlipShape(radius: 9, fold: 14, peel: peel).fill(isActive ? tone.surface : (hover.isOn ? tone.surfaceHover : tone.surface.opacity(0.6)))
            SlipFlap(radius: 9, fold: 14, peel: peel).fill(Brand.orange)
        }
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .animation(reduceMotion ? nil : Motion.glide, value: isActive)
        .animation(reduceMotion ? nil : Motion.peel, value: item.isPinned)
        .onHover { hover.isOn = $0 }
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            if !controller.isSelectionMode { controller.pasteItem(item) }
        })
        .onTapGesture {
            if controller.isSelectionMode || NSEvent.modifierFlags.contains(.command) {
                controller.toggleSelection(for: item.id)
            } else {
                controller.select(item)
            }
        }
        .contextMenu { ClipMenu(item: item, controller: controller, onTransform: onTransform, onEdit: onEdit) }
        .onDrag { item.dragProvider(store: controller.store) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.kind.displayName), \(item.displayTitle(concealed: concealed))")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private var thumbnail: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Group {
            if let color = item.parsedColor {
                shape.fill(Color(color))
            } else if let name = item.imageFileName, let image = controller.cachedImage(for: name) {
                Color.clear.overlay { Image(nsImage: image).resizable().scaledToFill() }.clipShape(shape)
            } else {
                shape.fill(tone.fill).overlay {
                    Image(systemName: item.kind.symbolName).font(.system(size: 12)).foregroundStyle(tone.secondary)
                }
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

// MARK: - Inspector

private struct StudioInspector: View {
    let item: ClipItem
    @Bindable var controller: PastabilityController
    let onTransform: () -> Void

    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let concealed = controller.isConcealed(item)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.displayTitle(concealed: concealed))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tone.text)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if !controller.isEditingSelectedClip {
                    Button("Edit") { withAnimation(reduceMotion ? nil : Motion.glide) { controller.beginEditing(item) } }
                        .buttonStyle(.slip(size: .small))
                }
            }
            if controller.isEditingSelectedClip {
                ClipEditor(item: item, controller: controller)
                Spacer(minLength: 0)
            } else {
                ClipPaper(item: item, controller: controller)
                ClipFacts(item: item)
                TagEditor(item: item, controller: controller)
                HStack(spacing: 8) {
                    Button { controller.pasteItem(item) } label: { Label("Paste", systemImage: "arrow.turn.down.left") }
                        .buttonStyle(.slip(.primary, size: .large, fillsWidth: true))
                    CopyButton(isCopied: controller.recentlyCopiedID == item.id, size: .large, fillsWidth: true) { controller.copyBackItem(item) }
                    SlipIconButton(symbol: "wand.and.stars", label: "Transform", shortcut: "⌘K", size: 36, action: onTransform)
                }
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(hex: 0x141312))
    }
}
