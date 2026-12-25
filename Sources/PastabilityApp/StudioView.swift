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

    var body: some View {
        let matches = controller.studioSection == .clips ? controller.filteredMatches : []
        let active = controller.activeMatch(in: matches)

        HStack(spacing: 0) {
            StudioSidebar(controller: controller).frame(width: 212)
            Rectangle().fill(tone.hairline).frame(width: 1)
            VStack(spacing: 0) {
                toolbar(count: matches.count)
                HStack(spacing: 0) {
                    section(matches: matches, active: active)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .bottom) { FloatingTray(controller: controller, isCompact: controller.inspectorOpen) }
                    if controller.inspectorOpen, controller.studioSection == .clips, let active {
                        Rectangle().fill(tone.hairline).frame(width: 1)
                        StudioInspector(item: active.item, controller: controller) { openTransform(active.item) }
                            .frame(width: 316)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }
        }
        .accessibilityHidden(controller.transformSurface == .studio)
        .overlay { transformOverlay(active?.item) }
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
                    prompt: controller.studioSection == .clips ? "Search clips" : "Search snippets",
                    text: $controller.searchQuery, focus: $searchFocused, onSubmit: pasteActive
                )
                .frame(minWidth: 130, maxWidth: 270)
            }
            switch controller.studioSection {
            case .clips:
                SlipSegments(
                    options: GalleryViewMode.allCases.map { .init(value: $0, title: $0.title, symbol: $0.symbol) },
                    selection: $controller.viewMode, iconsOnly: true
                )
                HStack(spacing: 2) {
                    Menu { ViewOptionsMenu(controller: controller) } label: {
                        SlipIcon(symbol: "line.3.horizontal.decrease", isOn: controller.dateRange != .allTime)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Dates, sorting and selection")
                    .accessibilityLabel("View Options")
                    SlipIconButton(symbol: "text.viewfinder", label: "Copy Text from Screen", shortcut: "⌃⌘T") {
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
        GeometryReader { geometry in
            let width = min(340, geometry.size.width * 0.6)
            let still = reduceMotion
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 16) {
                        ForEach(matches, id: \.item.id) { match in
                            slip(match, activeID: activeID, height: 320)
                                .frame(width: width)
                                .id(match.item.id)
                                .visualEffect { content, geometry in
                                    let viewport = geometry.bounds(of: .scrollView)?.width ?? 900
                                    let distance = (geometry.frame(in: .scrollView).midX - viewport / 2) / viewport
                                    let away = still ? 0 : min(abs(distance), 1)
                                    return content.scaleEffect(1 - 0.12 * away)
                                }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .scrollIndicators(.never)
                .contentMargins(.horizontal, (geometry.size.width - width) / 2, for: .scrollContent)
                .onAppear { if let activeID { proxy.scrollTo(activeID, anchor: .center) } }
                .onChange(of: controller.selectedItemID) { _, id in
                    if let id { withAnimation(anim) { proxy.scrollTo(id, anchor: .center) } }
                }
            }
        }
    }

    @ViewBuilder
    private func transformOverlay(_ item: ClipItem?) -> some View {
        ZStack {
            if controller.transformSurface == .studio, let item {
                Color.black.opacity(0.6)
                    .onTapGesture(perform: closeTransform)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                TransformView(item: item, controller: controller, onDismiss: closeTransform)
                    .frame(width: 700, height: 470)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tone.surface)
                            .shadow(color: .black.opacity(0.6), radius: 30, y: 12)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tone.hairline))
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .accessibilityAddTraits(.isModal)
            }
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
        case .clips:
            if let item = controller.activeMatch(in: controller.filteredMatches)?.item { controller.pasteItem(item) }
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
                        if controller.viewMode != .list, controller.searchQuery.isEmpty, !controller.isComposing {
                            Button("") { withAnimation(anim) { controller.moveSelection(by: -1, in: controller.filteredMatches) } }
                                .keyboardShortcut(.leftArrow, modifiers: [])
                            Button("") { withAnimation(anim) { controller.moveSelection(by: 1, in: controller.filteredMatches) } }
                                .keyboardShortcut(.rightArrow, modifiers: [])
                        }
                        Button("") {
                            if !TextFocus.selectedAll() { withAnimation(anim) { controller.selectAllVisible() } }
                        }
                        .keyboardShortcut("a", modifiers: .command)
                        Button("", action: toggleInspector).keyboardShortcut("i", modifiers: .command)
                    }
                }
                KeyCommands {
                    Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: .command)
                    Button("", action: dismissTopmost).keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
    }

    private func dismissTopmost() {
        withAnimation(anim) {
            if controller.isEditingSelectedClip {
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

    var body: some View {
        let kinds = Dictionary(grouping: controller.items, by: \.kind).mapValues(\.count)
        let workspaces = Dictionary(grouping: controller.items.compactMap(\.workspaceID)) { $0 }.mapValues(\.count)
        let isUnfiltered = controller.selectedFilter == nil && !controller.pinnedOnly
            && controller.activeTagFilter == nil && controller.activeWorkspaceID == nil

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 9) {
                        AppMark(size: 30)
                        Text("Pastability").font(.system(size: 16, weight: .heavy)).foregroundStyle(tone.text)
                    }
                    .padding(.leading, 5)
                    .padding(.bottom, 14)
                    row("All Clips", "tray.full", count: controller.items.count, isOn: showsClips && isUnfiltered) { show {} }
                    row("Pinned", "pin", count: controller.items.count(where: \.isPinned), isOn: showsClips && controller.pinnedOnly) {
                        show { controller.pinnedOnly = true }
                    }
                    row("Snippets", "text.quote", count: controller.snippets.count, isOn: controller.studioSection == .snippets) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.studioSection = .snippets }
                    }
                    row("Insights", "chart.bar", isOn: controller.studioSection == .insights) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.studioSection = .insights }
                    }

                    heading("Kinds")
                    ForEach(ClipKind.allCases.filter { kinds[$0] != nil }) { kind in
                        row(kind.displayName, kind.symbolName, count: kinds[kind], isOn: showsClips && controller.selectedFilter == kind) {
                            show { controller.selectedFilter = kind }
                        }
                    }

                    HStack {
                        heading("Workspaces")
                        Spacer()
                        SlipIconButton(symbol: "plus", label: "New Workspace", size: 22) {
                            withAnimation(reduceMotion ? nil : Motion.glide) { controller.showingNewWorkspaceComposer.toggle() }
                        }
                        .padding(.top, 12)
                    }
                    if controller.showingNewWorkspaceComposer {
                        WorkspaceComposer(controller: controller).padding(.bottom, 6)
                    }
                    ForEach(controller.workspaces) { workspace in
                        row(
                            workspace.name, nil, dot: .workspace(workspace.accentHex), count: workspaces[workspace.id],
                            isOn: showsClips && controller.activeWorkspaceID == workspace.id
                        ) { show { controller.activeWorkspaceID = workspace.id } }
                        .contextMenu {
                            Button("Remove “\(workspace.name)”") { controller.deleteWorkspace(workspace) }
                        }
                    }

                    if !controller.allTags.isEmpty {
                        heading("Tags")
                        ForEach(controller.allTags, id: \.self) { tag in
                            row(tag, "number", isOn: showsClips && controller.activeTagFilter == tag) {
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

    private func row(
        _ title: String, _ symbol: String?, dot: Color? = nil, count: Int? = nil, isOn: Bool, action: @escaping () -> Void
    ) -> some View {
        SidebarRow(title: title, symbol: symbol, dot: dot, count: count, isOn: isOn, namespace: namespace, action: action)
    }
}

private struct SidebarRow: View {
    let title: String
    let symbol: String?
    let dot: Color?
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
                    if let symbol { Image(systemName: symbol).font(.system(size: 12.5)) }
                    if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                }
                .frame(width: 18)
                Text(title).font(.system(size: 13, weight: isOn ? .bold : .medium)).lineLimit(1)
                Spacer(minLength: 4)
                if let count { Text("\(count)").font(.system(size: 11.5, weight: .semibold)).monospacedDigit().foregroundStyle(isOn ? SlipTone.paper.secondary : tone.tertiary) }
            }
            .foregroundStyle(isOn ? Brand.ink : tone.secondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Brand.paper)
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
