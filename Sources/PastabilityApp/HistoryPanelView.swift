import AppKit
import PastabilityCore
import SwiftUI

struct HistoryPanelView: View {
    @Bindable var controller: PastabilityController
    let onClose: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool

    private var matches: [SearchMatch] {
        controller.filteredMatches
    }

    private var sections: [TimelineSection] {
        controller.timelineSections
    }

    private var selectedMatch: SearchMatch? {
        if let id = controller.selectedItemID, let found = matches.first(where: { $0.item.id == id }) {
            return found
        }
        return matches.first
    }

    private var gridColumns: [GridItem] {
        let minWidth = max(210, 260 * controller.cardSizeScale)
        return [GridItem(.adaptive(minimum: minWidth, maximum: minWidth + 95), spacing: 14, alignment: .top)]
    }

    private var anim: Animation? {
        reduceMotion ? nil : PastabilityMotion.fluid
    }

    var body: some View {
        VStack(spacing: 0) {
            topCommandBar
            filterAndTimelineBar
            Divider().overlay(PastabilityTheme.border(for: scheme))

            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    // Main Scrollable Gallery or Compact List Canvas
                    mainGalleryCanvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Smooth Slide-Over Detail & Inline-Edit Inspector Drawer
                    if controller.inspectorOpen, let match = selectedMatch {
                        Divider().overlay(PastabilityTheme.border(for: scheme))
                        GalleryInspectorDrawer(
                            match: match,
                            controller: controller,
                            onClose: {
                                withAnimation(anim) { controller.inspectorOpen = false }
                            }
                        )
                        .frame(width: 360)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }

                // Floating Animated Bottom Stack (Undo + Multi-Select Batch Bar + Paste Queue)
                floatingBottomTray
            }

            Divider().overlay(PastabilityTheme.border(for: scheme))
            statusFooterBar
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .onAppear {
            if controller.selectedItemID == nil {
                controller.selectedItemID = matches.first?.item.id
            }
            searchFocused = true
        }
        .onChange(of: controller.searchQuery) { _, _ in
            controller.selectedItemID = matches.first?.item.id
        }
        .sheet(isPresented: $controller.showingSmartActions) {
            if let item = selectedMatch?.item {
                SmartActionsView(
                    item: item,
                    controller: controller,
                    onDismiss: { controller.showingSmartActions = false }
                )
            }
        }
        .background(keyboardShortcutsLayer)
    }

    // MARK: - 1. Top Studio Command Bar

    private var topCommandBar: some View {
        HStack(spacing: 12) {
            // Left: Brand identity + live animated status pill
            HStack(spacing: 9) {
                if let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 26, height: 26)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Pastability")
                        .font(.system(size: 14, weight: .black))
                        .tracking(-0.3)
                        .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                    Text("\(controller.items.count) clips · \(controller.totalPasteCount) pastes")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                }
            }
            .padding(.leading, 68) // Leave clean room for macOS window traffic lights

            // Live Animated Process / Capture Pill
            if controller.activityState != .idle {
                liveProcessPill
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }

            // Center: Wide Keyword + Semantic + Operator Search Bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(PastabilityTheme.cobaltLabel)

                TextField("Keyword, semantic meaning, or app:safari / tag:work…", text: $controller.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium))
                    .focused($searchFocused)
                    .onSubmit {
                        if let item = selectedMatch?.item {
                            controller.pasteItem(item)
                        }
                    }

                if !controller.searchQuery.isEmpty {
                    Text("\(matches.count)")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.studioPaper)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PastabilityTheme.cobaltLabel, in: Capsule())

                    Button {
                        withAnimation(anim) { controller.searchQuery = "" }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(PastabilityTheme.cardSurface(for: scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(searchFocused ? PastabilityTheme.cobaltLabel : PastabilityTheme.strongBorder(for: scheme), lineWidth: searchFocused ? 2 : 1.4)
                    )
            )
            .frame(maxWidth: 460)

            Spacer(minLength: 4)

            // Right: Gallery/List Switch, Select Mode, OCR, Clear Menu, Inspector, Settings
            HStack(spacing: 6) {
                // Gallery / List segmented toggle
                HStack(spacing: 2) {
                    ForEach(GalleryViewMode.allCases) { mode in
                        Button {
                            withAnimation(anim) { controller.viewMode = mode }
                        } label: {
                            Image(systemName: mode.symbol)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(controller.viewMode == mode ? PastabilityTheme.studioPaper : PastabilityTheme.primaryText(for: scheme))
                                .frame(width: 28, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(controller.viewMode == mode ? PastabilityTheme.archivalInk : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("\(mode.title) View")
                    }
                }
                .padding(2)
                .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 8))

                // Multi-Select Toggle
                Button {
                    withAnimation(anim) {
                        if controller.isSelectionMode {
                            controller.clearSelection()
                        } else {
                            controller.isSelectionMode = true
                        }
                    }
                } label: {
                    Label(controller.isSelectionMode ? "Done" : "Select", systemImage: controller.isSelectionMode ? "checkmark.circle.fill" : "checklist")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(controller.isSelectionMode ? PastabilityTheme.studioPaper : PastabilityTheme.primaryText(for: scheme))
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(controller.isSelectionMode ? PastabilityTheme.cobaltLabel : PastabilityTheme.subtleSurface(for: scheme))
                        )
                }
                .buttonStyle(.plain)
                .help("Multi-select clips to Merge, Queue, Pin, or Delete")

                // Interactive Screen OCR
                Button {
                    controller.triggerInteractiveScreenOCR()
                } label: {
                    Label("OCR", systemImage: "text.viewfinder")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.studioPaper)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(PastabilityTheme.craftOrange, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(PastabilityTheme.archivalInk, lineWidth: 1.2))
                }
                .buttonStyle(.plain)
                .help("Extract text from screen region (⌃⌘T)")

                // Clear History Menu
                Menu {
                    Button("Clear Unpinned History", role: .destructive) {
                        withAnimation(anim) { controller.clearUnpinnedHistory(olderThanDays: nil) }
                    }
                    Button("Clear Clips Older Than 7 Days") {
                        withAnimation(anim) { controller.clearUnpinnedHistory(olderThanDays: 7) }
                    }
                    Button("Clear Clips Older Than 30 Days") {
                        withAnimation(anim) { controller.clearUnpinnedHistory(olderThanDays: 30) }
                    }
                    Divider()
                    Button("Backup Now to Documents") {
                        controller.runBackupNow()
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PastabilityTheme.shearCrimson)
                        .frame(width: 30, height: 30)
                        .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 8))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 30, height: 30)
                .help("Clear history options (with Undo)")

                // Inspector Drawer Toggle
                Button {
                    withAnimation(anim) { controller.inspectorOpen.toggle() }
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(controller.inspectorOpen ? PastabilityTheme.studioPaper : PastabilityTheme.primaryText(for: scheme))
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(controller.inspectorOpen ? PastabilityTheme.archivalInk : PastabilityTheme.subtleSurface(for: scheme))
                        )
                }
                .buttonStyle(.plain)
                .help("Toggle Clip Detail & Editor Drawer (⌘I)")

                // Preferences
                Button {
                    controller.onOpenPreferences?()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                        .frame(width: 30, height: 30)
                        .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .help("Preferences (⌘,)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(PastabilityTheme.chromeSurface(for: scheme))
        .animation(anim, value: controller.activityState)
    }

    @ViewBuilder
    private var liveProcessPill: some View {
        switch controller.activityState {
        case .idle:
            EmptyView()
        case .processing(let label, let symbol):
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(PastabilityTheme.craftOrange)
                Text(label)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PastabilityTheme.studioPaper)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(PastabilityTheme.archivalInk, in: Capsule())
        case .completed(let label, let symbol):
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PastabilityTheme.emeraldMint)
                Text(label)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(PastabilityTheme.emeraldMint.opacity(0.16))
                    .overlay(Capsule().stroke(PastabilityTheme.emeraldMint.opacity(0.55), lineWidth: 1))
            )
        }
    }

    // MARK: - 2. Filter, Date Range, Sort & Zoom Strip

    private var filterAndTimelineBar: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    filterPill(title: "All", count: controller.items.count, active: controller.selectedFilter == nil && !controller.pinnedOnly && controller.activeTagFilter == nil && controller.activeAppFilter == nil) {
                        withAnimation(anim) {
                            controller.selectedFilter = nil
                            controller.pinnedOnly = false
                            controller.activeTagFilter = nil
                            controller.activeAppFilter = nil
                        }
                    }

                    filterPill(title: "Pinned", symbol: "pin.fill", count: controller.items.filter(\.isPinned).count, active: controller.pinnedOnly) {
                        withAnimation(anim) {
                            controller.pinnedOnly.toggle()
                            if controller.pinnedOnly { controller.selectedFilter = nil }
                        }
                    }

                    ForEach(ClipKind.allCases) { kind in
                        let c = controller.items.filter { $0.kind == kind }.count
                        if c > 0 || controller.selectedFilter == kind {
                            filterPill(title: kind.displayName, symbol: kind.symbolName, count: c, active: controller.selectedFilter == kind) {
                                withAnimation(anim) {
                                    controller.pinnedOnly = false
                                    controller.selectedFilter = (controller.selectedFilter == kind) ? nil : kind
                                }
                            }
                        }
                    }

                    // Active tag chips if present
                    if !controller.allTags.isEmpty {
                        Divider().frame(height: 16).padding(.horizontal, 2)
                        ForEach(controller.allTags.prefix(6), id: \.self) { tag in
                            filterPill(title: "#\(tag)", active: controller.activeTagFilter == tag) {
                                withAnimation(anim) {
                                    controller.activeTagFilter = (controller.activeTagFilter == tag) ? nil : tag
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            Spacer(minLength: 6)

            // Date Range Picker
            Menu {
                ForEach(DateRangeFilter.allCases) { range in
                    Button {
                        withAnimation(anim) { controller.dateRange = range }
                    } label: {
                        HStack {
                            Text(range.displayName)
                            if controller.dateRange == range { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                Label(controller.dateRange.displayName, systemImage: "calendar")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(controller.dateRange == .allTime ? PastabilityTheme.primaryText(for: scheme) : PastabilityTheme.cobaltLabel)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 7))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            // Sort Order Picker
            Menu {
                ForEach(ClipSortOrder.allCases) { order in
                    Button {
                        withAnimation(anim) { controller.sortOrder = order }
                    } label: {
                        HStack {
                            Text(order.displayName)
                            if controller.sortOrder == order { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                Label(controller.sortOrder.displayName, systemImage: "arrow.up.arrow.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 7))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            // Gallery Card Zoom Slider (only in Gallery mode)
            if controller.viewMode == .gallery {
                HStack(spacing: 4) {
                    Image(systemName: "square.grid.3x3")
                        .font(.system(size: 10))
                        .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                    Slider(value: $controller.cardSizeScale, in: 0.85...1.35)
                        .frame(width: 68)
                        .controlSize(.mini)
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 11))
                        .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                }
                .help("Resize gallery cards")
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .background(PastabilityTheme.chromeSurface(for: scheme))
    }

    private func filterPill(
        title: String,
        symbol: String? = nil,
        count: Int? = nil,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 11, weight: .bold))
                if let count {
                    Text("\(count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .opacity(0.72)
                }
            }
            .foregroundStyle(active ? PastabilityTheme.studioPaper : PastabilityTheme.primaryText(for: scheme))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(active ? PastabilityTheme.archivalInk : PastabilityTheme.cardSurface(for: scheme))
                    .overlay(
                        Capsule().stroke(
                            active ? PastabilityTheme.craftOrange : PastabilityTheme.border(for: scheme),
                            lineWidth: active ? 1.5 : 1
                        )
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. Scrollable Timeline Gallery Canvas

    @ViewBuilder
    private var mainGalleryCanvas: some View {
        if matches.isEmpty {
            emptyState
        } else if controller.viewMode == .coverFlow {
            // Horizontal Expand-in-Middle / Shrink-at-Edges Cover-Flow Scroll Gallery!
            ZStack {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 18) {
                            ForEach(matches, id: \.item.id) { match in
                                let isReduce = reduceMotion
                                GalleryClipCard(
                                    match: match,
                                    controller: controller,
                                    isFocused: selectedMatch?.item.id == match.item.id,
                                    isMultiSelected: controller.selectedIDs.contains(match.item.id)
                                )
                                .frame(width: 320 * controller.cardSizeScale, height: 340 * controller.cardSizeScale)
                                .id(match.item.id)
                                .visualEffect { content, geometry in
                                    let frame = geometry.frame(in: .scrollView)
                                    let viewportWidth = max(geometry.bounds(of: .scrollView)?.width ?? 900, 360)
                                    let delta = frame.midX - (viewportWidth * 0.5)
                                    let normalized = max(-1.0, min(1.0, delta / (viewportWidth * 0.46)))
                                    let focus = 0.5 * (1.0 + cos(normalized * .pi))
                                    let scale = isReduce ? 1.0 : (0.72 + 0.32 * focus)
                                    let opacity = isReduce ? 1.0 : (0.34 + 0.66 * focus)
                                    let angle = isReduce ? 0.0 : (-normalized * 16.0)

                                    return content
                                        .scaleEffect(scale)
                                        .opacity(opacity)
                                        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                                }
                                .onTapGesture {
                                    withAnimation(anim) {
                                        controller.selectedItemID = match.item.id
                                        proxy.scrollTo(match.item.id, anchor: .center)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 36)
                    }
                    .contentMargins(.horizontal, 260, for: .scrollContent)
                }

                // Pure-black horizontal edge fades + subtle top/bottom Craft Orange viewfinder ticks
                HStack(spacing: 0) {
                    LinearGradient(colors: [Color.black, Color.black.opacity(0)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 90)
                    Spacer()
                    LinearGradient(colors: [Color.black.opacity(0), Color.black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 90)
                }
                .allowsHitTesting(false)

                VStack {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5).fill(PastabilityTheme.craftOrange).frame(width: 28, height: 3)
                        Circle().fill(PastabilityTheme.shearCrimson).frame(width: 4, height: 4)
                    }
                    .padding(.top, 14)
                    Spacer()
                    HStack(spacing: 4) {
                        Circle().fill(PastabilityTheme.cobaltLabel).frame(width: 4, height: 4)
                        RoundedRectangle(cornerRadius: 1.5).fill(PastabilityTheme.craftOrange).frame(width: 28, height: 3)
                    }
                    .padding(.bottom, 18)
                }
                .allowsHitTesting(false)
            }
            .background(Color.black)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(sections) { section in
                        VStack(alignment: .leading, spacing: 12) {
                            // Crisp Archival Timeline Header
                            HStack(spacing: 8) {
                                Text(section.title.uppercased())
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                                    .tracking(0.9)
                                    .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                                Text("\(section.matches.count)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(PastabilityTheme.subtleSurface(for: scheme), in: Capsule())
                                Rectangle()
                                    .fill(PastabilityTheme.border(for: scheme))
                                    .frame(height: 1)
                            }

                            if controller.viewMode == .gallery {
                                LazyVGrid(columns: gridColumns, spacing: 14) {
                                    ForEach(section.matches, id: \.item.id) { match in
                                        GalleryClipCard(
                                            match: match,
                                            controller: controller,
                                            isFocused: selectedMatch?.item.id == match.item.id,
                                            isMultiSelected: controller.selectedIDs.contains(match.item.id)
                                        )
                                        .transition(.asymmetric(
                                            insertion: .scale(scale: 0.94).combined(with: .opacity),
                                            removal: .scale(scale: 0.90).combined(with: .opacity)
                                        ))
                                    }
                                }
                            } else {
                                LazyVStack(spacing: 7) {
                                    ForEach(section.matches, id: \.item.id) { match in
                                        CompactClipRow(
                                            match: match,
                                            controller: controller,
                                            isFocused: selectedMatch?.item.id == match.item.id,
                                            isMultiSelected: controller.selectedIDs.contains(match.item.id)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, bottomScrollPadding)
                .animation(anim, value: matches.map(\.item.id))
            }
            .background(PastabilityTheme.surface(for: scheme))
        }
    }

    private var bottomScrollPadding: CGFloat {
        var pad: CGFloat = 24
        if controller.latestUndo != nil { pad += 54 }
        if !controller.selectedIDs.isEmpty || controller.isSelectionMode { pad += 60 }
        if !controller.pasteQueue.isEmpty { pad += 58 }
        return pad
    }

    // MARK: - 4. Floating Animated Bottom Tray (Undo + Batch Bar + Paste Queue)

    private var floatingBottomTray: some View {
        VStack(spacing: 8) {
            // Undo Delete / Clear Forgiveness Pill
            if let undo = controller.latestUndo {
                HStack(spacing: 12) {
                    Image(systemName: "trash.slash.fill")
                        .foregroundStyle(PastabilityTheme.craftOrange)
                    Text(undo.label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PastabilityTheme.studioPaper)
                    Button {
                        withAnimation(anim) { controller.undoLastDelete() }
                    } label: {
                        Text("Undo")
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(PastabilityTheme.archivalInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(PastabilityTheme.craftOrange, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(
                    Capsule()
                        .fill(PastabilityTheme.archivalInk)
                        .overlay(Capsule().stroke(PastabilityTheme.studioPaper.opacity(0.24), lineWidth: 1.5))
                )
                .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Multi-Select Batch Action Bar
            if controller.isSelectionMode || !controller.selectedIDs.isEmpty {
                HStack(spacing: 10) {
                    Text("\(controller.selectedIDs.count) SELECTED")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.craftOrange)

                    Button("Select All") {
                        withAnimation(anim) { controller.selectAllVisible() }
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.85))
                    .buttonStyle(.plain)

                    Divider().frame(height: 16).overlay(Color.white.opacity(0.25))

                    Button {
                        controller.copyMergedSelection(separator: "\n\n", saveMergedClip: false)
                    } label: {
                        Label(controller.selectedIDs.count > 1 ? "Merge & Copy" : "Copy Back", systemImage: "doc.on.doc.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(PastabilityTheme.cobaltLabel, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.selectedIDs.isEmpty)

                    Button {
                        withAnimation(anim) { controller.enqueueSelected() }
                    } label: {
                        Label("+ Paste Queue", systemImage: "list.number")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.selectedIDs.isEmpty)

                    Button {
                        withAnimation(anim) { controller.pinSelected(true) }
                    } label: {
                        Label("Pin", systemImage: "pin.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.selectedIDs.isEmpty)

                    Button {
                        withAnimation(anim) { controller.deleteSelected() }
                    } label: {
                        Label("Delete", systemImage: "trash.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(PastabilityTheme.shearCrimson, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.selectedIDs.isEmpty)

                    Button {
                        withAnimation(anim) { controller.clearSelection() }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    Capsule()
                        .fill(PastabilityTheme.archivalInk)
                        .overlay(Capsule().stroke(PastabilityTheme.cobaltLabel.opacity(0.75), lineWidth: 1.5))
                )
                .shadow(color: .black.opacity(0.30), radius: 16, x: 0, y: 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Live Sequential Paste Queue Strip
            if !controller.pasteQueue.isEmpty {
                HStack(spacing: 10) {
                    Label("PASTE QUEUE (\(controller.pasteQueue.count))", systemImage: "list.number")
                        .font(.system(size: 10.5, weight: .black, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.craftOrange)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(controller.queuedClips.enumerated()), id: \.element.id) { index, qItem in
                                HStack(spacing: 4) {
                                    Text("\(index + 1).")
                                        .font(.system(size: 10, weight: .black, design: .monospaced))
                                        .foregroundStyle(PastabilityTheme.craftOrange)
                                    Text(qItem.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(PastabilityTheme.studioPaper)
                                        .lineLimit(1)
                                        .frame(maxWidth: 120)
                                    Button {
                                        withAnimation(anim) { controller.removeFromQueue(qItem.id) }
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.65))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                    .frame(maxWidth: 380)

                    Button {
                        withAnimation(anim) { controller.pasteNextFromQueue() }
                    } label: {
                        Label("Paste Next ⌃⌘B", systemImage: "arrow.right.doc.on.clipboard")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(PastabilityTheme.archivalInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(PastabilityTheme.craftOrange, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button("Clear") {
                        withAnimation(anim) { controller.clearQueue() }
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.7))
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(
                    Capsule()
                        .fill(PastabilityTheme.archivalInk)
                        .overlay(Capsule().stroke(PastabilityTheme.craftOrange.opacity(0.75), lineWidth: 1.5))
                )
                .shadow(color: .black.opacity(0.30), radius: 16, x: 0, y: 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 14)
        .animation(anim, value: controller.latestUndo != nil)
        .animation(anim, value: controller.selectedIDs.count)
        .animation(anim, value: controller.pasteQueue.count)
    }

    // MARK: - 5. Empty State & Footer

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: controller.searchQuery.isEmpty ? "square.grid.2x2" : "magnifyingglass")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(PastabilityTheme.warmDeskMauve)
            Text(controller.searchQuery.isEmpty
                 ? "Your Pastability Gallery is ready"
                 : "No matching clips for \"\(controller.searchQuery)\"")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
            Text(controller.searchQuery.isEmpty
                 ? "Copy text, links, code, colors, screenshots, or files anywhere on your Mac."
                 : "Try clearing a filter, checking All Time, or searching by concept (e.g. flight, invoice, code).")
                .font(.system(size: 12.5))
                .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))

            if controller.selectedFilter != nil || controller.pinnedOnly || controller.dateRange != .allTime || !controller.searchQuery.isEmpty || controller.activeTagFilter != nil {
                Button("Reset All Filters") {
                    withAnimation(anim) {
                        controller.searchQuery = ""
                        controller.selectedFilter = nil
                        controller.pinnedOnly = false
                        controller.dateRange = .allTime
                        controller.activeTagFilter = nil
                        controller.activeAppFilter = nil
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(PastabilityTheme.cobaltLabel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statusFooterBar: some View {
        HStack(spacing: 14) {
            shortcutHint("↩", "Paste")
            shortcutHint("⌘C", "Copy Back")
            shortcutHint("⌘K", "Smart Actions")
            shortcutHint("⌘I", "Inspect / Edit")
            shortcutHint("⌘P", "Pin")
            shortcutHint("⌃⌘B", "Paste Queue")
            shortcutHint("⌃⌘T", "OCR")
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(controller.isPaused ? PastabilityTheme.shearCrimson : PastabilityTheme.emeraldMint)
                    .frame(width: 7, height: 7)
                Text(controller.isPaused ? "PAUSED" : "LOCAL VAULT · \(matches.count) OF \(controller.items.count)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(PastabilityTheme.chromeSurface(for: scheme))
    }

    private func shortcutHint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(PastabilityTheme.cardSurface(for: scheme), in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PastabilityTheme.border(for: scheme), lineWidth: 1))
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
        }
    }

    // Keyboard shortcuts layer
    private var keyboardShortcutsLayer: some View {
        Group {
            Button("") { moveSelection(by: -1) }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { moveSelection(by: 1) }
                .keyboardShortcut(.rightArrow, modifiers: [])
            Button("") { moveSelection(by: -1) }
                .keyboardShortcut(.upArrow, modifiers: [])
            Button("") { moveSelection(by: 1) }
                .keyboardShortcut(.downArrow, modifiers: [])
            Button("") {
                if let item = selectedMatch?.item { controller.copyBackItem(item) }
            }
            .keyboardShortcut("c", modifiers: .command)
            Button("") {
                if let item = selectedMatch?.item { controller.pasteItem(item, plainTextOnly: true) }
            }
            .keyboardShortcut(.return, modifiers: .shift)
            Button("") {
                if selectedMatch != nil { controller.showingSmartActions = true }
            }
            .keyboardShortcut("k", modifiers: .command)
            Button("") {
                withAnimation(anim) { controller.inspectorOpen.toggle() }
            }
            .keyboardShortcut("i", modifiers: .command)
            Button("") {
                if let item = selectedMatch?.item {
                    withAnimation(anim) { controller.togglePin(item) }
                }
            }
            .keyboardShortcut("p", modifiers: .command)
            Button("") {
                withAnimation(anim) { controller.selectAllVisible() }
            }
            .keyboardShortcut("a", modifiers: .command)
            Button("") {
                if let item = selectedMatch?.item {
                    withAnimation(anim) { controller.deleteItem(item) }
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            Button("") {
                if controller.latestUndo != nil {
                    withAnimation(anim) { controller.undoLastDelete() }
                }
            }
            .keyboardShortcut("z", modifiers: .command)
            Button("") {
                if controller.inspectorOpen {
                    withAnimation(anim) { controller.inspectorOpen = false }
                } else if !controller.selectedIDs.isEmpty || controller.isSelectionMode {
                    withAnimation(anim) { controller.clearSelection() }
                } else {
                    onClose()
                }
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
    }

    private func moveSelection(by delta: Int) {
        guard !matches.isEmpty else { return }
        guard let currentID = selectedMatch?.item.id,
              let idx = matches.firstIndex(where: { $0.item.id == currentID }) else {
            controller.selectedItemID = matches.first?.item.id
            return
        }
        let next = min(max(idx + delta, 0), matches.count - 1)
        controller.selectedItemID = matches[next].item.id
    }
}

// MARK: - Rich Tactile Gallery Card

private struct GalleryClipCard: View {
    let match: SearchMatch
    let controller: PastabilityController
    let isFocused: Bool
    let isMultiSelected: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: ClipItem { match.item }
    private var isHovered: Bool { controller.hoveredCardID == item.id }
    private var wasJustCopied: Bool { controller.recentlyCopiedID == item.id }
    private var queuePosition: Int? { controller.pasteQueue.firstIndex(of: item.id).map { $0 + 1 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Card Top Strip: Type Badge + App Origin + Pin / Select / Queue
            HStack(spacing: 6) {
                if controller.isSelectionMode || isHovered || isMultiSelected {
                    Button {
                        withAnimation(reduceMotion ? nil : PastabilityMotion.snappy) {
                            controller.toggleSelection(for: item.id)
                        }
                    } label: {
                        Image(systemName: isMultiSelected ? "checkmark.square.fill" : "square")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(isMultiSelected ? PastabilityTheme.cobaltLabel : PastabilityTheme.secondaryText(for: scheme))
                    }
                    .buttonStyle(.plain)
                }

                // Type pill
                HStack(spacing: 4) {
                    Image(systemName: item.kind.symbolName)
                        .font(.system(size: 9.5, weight: .bold))
                    Text((item.codeLanguage ?? item.kind.displayName).uppercased())
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                }
                .foregroundStyle(PastabilityTheme.studioPaper)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3)
                .background(PastabilityTheme.badgeColor(for: item.kind), in: RoundedRectangle(cornerRadius: 5))

                if let appIcon = controller.appIcon(for: item.sourceBundleID) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 14, height: 14)
                }
                if let appName = item.sourceAppName {
                    Text(appName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if let qPos = queuePosition {
                    Text("#\(qPos)")
                        .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.archivalInk)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(PastabilityTheme.craftOrange, in: Capsule())
                }

                if match.matchedSemantically {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(PastabilityTheme.craftOrange)
                        .help("Matched by semantic meaning")
                }

                Button {
                    withAnimation(reduceMotion ? nil : PastabilityMotion.snappy) {
                        controller.togglePin(item)
                    }
                } label: {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(item.isPinned ? PastabilityTheme.craftOrange : PastabilityTheme.secondaryText(for: scheme).opacity(isHovered ? 0.9 : 0.35))
                }
                .buttonStyle(.plain)
                .help(item.isPinned ? "Unpin" : "Pin clip")
            }
            .padding(.horizontal, 12)
            .padding(.top, 11)
            .padding(.bottom, 8)

            // Card Main Visual Content Body
            cardHeroBody
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 96 * controller.cardSizeScale, maxHeight: 132 * controller.cardSizeScale, alignment: .topLeading)

            // Tag pills (if any)
            if !item.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(item.tags.prefix(3), id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.cobaltLabel)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PastabilityTheme.cobaltLabel.opacity(0.12), in: Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }

            Divider()
                .overlay(PastabilityTheme.border(for: scheme).opacity(0.7))
                .padding(.top, 8)

            // Card Bottom Footer: Exact Date & Time + Reuse Count + Instant Action Buttons
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(PastabilityDateFormat.cardStamp(item.createdAt))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.primaryText(for: scheme).opacity(0.78))
                    HStack(spacing: 4) {
                        Text(item.createdAt, style: .relative)
                        if item.pasteCount > 0 {
                            Text("·")
                            Text("×\(item.pasteCount)")
                                .foregroundStyle(PastabilityTheme.cobaltLabel)
                        }
                    }
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                }

                Spacer(minLength: 4)

                // Always-ready tactile quick action buttons
                HStack(spacing: 4) {
                    Button {
                        controller.copyBackItem(item)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(PastabilityTheme.cobaltLabel, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help("Copy back to clipboard (keeps gallery open)")

                    if isHovered || isFocused {
                        Button {
                            withAnimation(reduceMotion ? nil : PastabilityMotion.snappy) {
                                controller.enqueueItem(item.id)
                            }
                        } label: {
                            Image(systemName: "text.badge.plus")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                                .frame(width: 24, height: 24)
                                .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help("Add to Sequential Paste Queue (⌃⌘B)")

                        Button {
                            withAnimation(reduceMotion ? nil : PastabilityMotion.fluid) {
                                controller.openInspector(for: item)
                            }
                        } label: {
                            Image(systemName: "eye")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                                .frame(width: 24, height: 24)
                                .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help("Inspect, edit, or transform")

                        Button {
                            withAnimation(reduceMotion ? nil : PastabilityMotion.fluid) {
                                controller.deleteItem(item)
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.shearCrimson)
                                .frame(width: 24, height: 24)
                                .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help("Delete clip (Undo available)")
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(PastabilityTheme.subtleSurface(for: scheme).opacity(0.45))
        }
        .background(
            ZStack {
                DogEarCardShape(cornerRadius: 14, foldSize: 20)
                    .fill(PastabilityTheme.cardSurface(for: scheme))
                DogEarFoldTriangle(foldSize: 20)
                    .fill(PastabilityTheme.foldColor(for: item, isSelected: isMultiSelected || isFocused))
            }
        )
        .clipShape(DogEarCardShape(cornerRadius: 14, foldSize: 20))
        .overlay(
            DogEarCardShape(cornerRadius: 14, foldSize: 20)
                .stroke(
                    isMultiSelected ? PastabilityTheme.cobaltLabel :
                        (isFocused ? PastabilityTheme.craftOrange :
                            (isHovered ? PastabilityTheme.strongBorder(for: scheme) : PastabilityTheme.border(for: scheme))),
                    lineWidth: (isMultiSelected || isFocused) ? 2.2 : (isHovered ? 1.6 : 1.1)
                )
        )
        .overlay(alignment: .center) {
            // Animated Tactile "Copied Back ✓" Stamp
            if wasJustCopied {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .black))
                    Text("COPIED BACK")
                        .font(.system(size: 11.5, weight: .black, design: .monospaced))
                }
                .foregroundStyle(PastabilityTheme.studioPaper)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(PastabilityTheme.archivalInk)
                        .overlay(Capsule().stroke(PastabilityTheme.emeraldMint, lineWidth: 2))
                )
                .shadow(color: .black.opacity(0.32), radius: 10, x: 0, y: 4)
                .transition(.scale(scale: 0.72).combined(with: .opacity))
            }
        }
        .shadow(
            color: Color.black.opacity(isHovered ? (scheme == .dark ? 0.42 : 0.16) : (scheme == .dark ? 0.24 : 0.07)),
            radius: isHovered ? 12 : 4,
            x: 0,
            y: isHovered ? 6 : 2
        )
        .scaleEffect(wasJustCopied ? 0.985 : (isHovered && !reduceMotion ? 1.012 : 1.0))
        .animation(reduceMotion ? nil : PastabilityMotion.snappy, value: isHovered)
        .animation(reduceMotion ? nil : PastabilityMotion.stamp, value: wasJustCopied)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                controller.hoveredCardID = item.id
            } else if controller.hoveredCardID == item.id {
                controller.hoveredCardID = nil
            }
        }
        .onTapGesture(count: 2) {
            controller.pasteItem(item)
        }
        .onTapGesture(count: 1) {
            if NSEvent.modifierFlags.contains(.command) || controller.isSelectionMode {
                withAnimation(reduceMotion ? nil : PastabilityMotion.snappy) {
                    controller.toggleSelection(for: item.id)
                }
            } else {
                controller.selectedItemID = item.id
            }
        }
        .contextMenu {
            Button("Copy Back to Clipboard") { controller.copyBackItem(item) }
            Button("Paste into Previous App") { controller.pasteItem(item) }
            Button("Paste Clean Plain Text") { controller.pasteItem(item, plainTextOnly: true) }
            Divider()
            Button("Inspect & Edit…") {
                withAnimation(reduceMotion ? nil : PastabilityMotion.fluid) { controller.openInspector(for: item) }
            }
            Button("Smart Paste Actions (⌘K)…") {
                controller.selectedItemID = item.id
                controller.showingSmartActions = true
            }
            Button("Add to Paste Queue (⌃⌘B)") { controller.enqueueItem(item.id) }
            Button(item.isPinned ? "Unpin" : "Pin to Top") { controller.togglePin(item) }
            Divider()
            Button("Delete", role: .destructive) { controller.deleteItem(item) }
        }
        .onDrag {
            if let fileName = item.imageFileName {
                return NSItemProvider(contentsOf: controller.store.imageURL(for: fileName)) ?? NSItemProvider(object: item.title as NSString)
            }
            return NSItemProvider(object: (item.textContent.isEmpty ? item.title : item.textContent) as NSString)
        }
    }

    @ViewBuilder
    private var cardHeroBody: some View {
        switch item.kind {
        case .color:
            if let color = item.parsedColor {
                VStack(alignment: .leading, spacing: 8) {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color(red: color.red, green: color.green, blue: color.blue, opacity: color.alpha))
                        .frame(maxWidth: .infinity, minHeight: 58, maxHeight: 74)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(PastabilityTheme.strongBorder(for: scheme), lineWidth: 1.5))

                    HStack {
                        Text(color.hexString)
                            .font(.system(size: 13.5, weight: .black, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                        Spacer()
                        Text(color.rgbString)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                            .lineLimit(1)
                    }
                }
            }

        case .image, .screenshot:
            VStack(alignment: .leading, spacing: 6) {
                if let fileName = item.imageFileName,
                   let img = controller.cachedImage(for: fileName) {
                    ZStack(alignment: .topTrailing) {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 88)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(PastabilityTheme.border(for: scheme), lineWidth: 1))

                        if let ocr = item.ocrText, !ocr.isEmpty {
                            Text("OCR")
                                .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(PastabilityTheme.archivalInk.opacity(0.85), in: RoundedRectangle(cornerRadius: 4))
                                .padding(5)
                        }
                    }
                }
                Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: scheme))
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                    .lineLimit(1)
            }

        case .code:
            VStack(alignment: .leading, spacing: 5) {
                Text(PastabilityTheme.highlightedAttributedString(for: String(item.textContent.prefix(260)), scheme: scheme, fontSize: 10.5))
                    .lineLimit(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(PastabilityTheme.subtleSurface(for: scheme).opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
            }

        case .link:
            VStack(alignment: .leading, spacing: 6) {
                Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: scheme))
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(PastabilityTheme.cobaltLabel)
                    .lineLimit(2)
                Text(PastabilityTheme.keywordHighlighted(item.textContent, terms: match.highlightedTerms, scheme: scheme))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                    .lineLimit(3)
            }

        case .file:
            HStack(spacing: 10) {
                if let first = item.filePaths.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: first))
                        .resizable()
                        .frame(width: 42, height: 42)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: scheme))
                        .font(.system(size: 12.5, weight: .bold))
                        .lineLimit(2)
                    Text(item.filePaths.first ?? "")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                        .lineLimit(2)
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)

        default:
            VStack(alignment: .leading, spacing: 5) {
                Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: scheme))
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                    .lineLimit(1)
                Text(PastabilityTheme.keywordHighlighted(item.previewLine, terms: match.highlightedTerms, scheme: scheme))
                    .font(.system(size: 11.5))
                    .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            }
        }
    }
}

// MARK: - Compact List Mode Row

private struct CompactClipRow: View {
    let match: SearchMatch
    let controller: PastabilityController
    let isFocused: Bool
    let isMultiSelected: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: ClipItem { match.item }

    var body: some View {
        HStack(spacing: 10) {
            if controller.isSelectionMode || isMultiSelected {
                Button {
                    controller.toggleSelection(for: item.id)
                } label: {
                    Image(systemName: isMultiSelected ? "checkmark.square.fill" : "square")
                        .foregroundStyle(isMultiSelected ? PastabilityTheme.cobaltLabel : PastabilityTheme.secondaryText(for: scheme))
                }
                .buttonStyle(.plain)
            }

            if let color = item.parsedColor {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(red: color.red, green: color.green, blue: color.blue, opacity: color.alpha))
                    .frame(width: 28, height: 28)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(PastabilityTheme.strongBorder(for: scheme), lineWidth: 1.2))
            } else if let fileName = item.imageFileName, let img = controller.cachedImage(for: fileName) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Image(systemName: item.kind.symbolName)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(PastabilityTheme.badgeColor(for: item.kind))
                    .frame(width: 28, height: 28)
                    .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 6))
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: scheme))
                        .font(.system(size: 12.5, weight: .bold))
                        .lineLimit(1)
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(PastabilityTheme.craftOrange)
                    }
                    if item.pasteCount > 0 {
                        Text("×\(item.pasteCount)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.cobaltLabel)
                    }
                }
                Text(PastabilityTheme.keywordHighlighted(item.previewLine, terms: match.highlightedTerms, scheme: scheme))
                    .font(.system(size: 11, design: item.kind == .code ? .monospaced : .default))
                    .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(PastabilityDateFormat.cardStamp(item.createdAt))
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))

            Button("Copy") {
                controller.copyBackItem(item)
            }
            .font(.system(size: 11, weight: .bold))
            .buttonStyle(.borderedProminent)
            .tint(PastabilityTheme.cobaltLabel)
            .controlSize(.small)

            Button {
                withAnimation(reduceMotion ? nil : PastabilityMotion.fluid) {
                    controller.openInspector(for: item)
                }
            } label: {
                Image(systemName: "eye")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                withAnimation(reduceMotion ? nil : PastabilityMotion.fluid) {
                    controller.deleteItem(item)
                }
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(PastabilityTheme.shearCrimson)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(PastabilityTheme.cardSurface(for: scheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isFocused ? PastabilityTheme.craftOrange : PastabilityTheme.border(for: scheme), lineWidth: isFocused ? 2 : 1)
                )
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { controller.pasteItem(item) }
        .onTapGesture(count: 1) {
            if NSEvent.modifierFlags.contains(.command) || controller.isSelectionMode {
                controller.toggleSelection(for: item.id)
            } else {
                controller.selectedItemID = item.id
            }
        }
    }
}

// MARK: - Slide-Over Detail, Metadata & Inline Edit Drawer

private struct GalleryInspectorDrawer: View {
    let match: SearchMatch
    @Bindable var controller: PastabilityController
    let onClose: () -> Void

    @Environment(\.colorScheme) private var scheme
    private var item: ClipItem { match.item }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Drawer Header
            HStack {
                Text(item.kind.displayName.uppercased())
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundStyle(PastabilityTheme.studioPaper)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(PastabilityTheme.badgeColor(for: item.kind), in: RoundedRectangle(cornerRadius: 5))

                if let lang = item.codeLanguage {
                    Text(lang)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 5))
                }

                Spacer()

                if !item.textContent.isEmpty {
                    Button(controller.isEditingSelectedClip ? "Cancel" : "Edit") {
                        if controller.isEditingSelectedClip {
                            controller.isEditingSelectedClip = false
                        } else {
                            controller.beginEditing(item)
                        }
                    }
                    .font(.system(size: 11, weight: .bold))
                }

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                }
                .buttonStyle(.plain)
            }

            // Title & Full Timestamps
            if controller.isEditingSelectedClip {
                TextField("Title", text: $controller.editTitleDraft)
                    .textFieldStyle(.roundedBorder)
            } else {
                Text(item.title)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(PastabilityTheme.primaryText(for: scheme))
                    .lineLimit(3)
            }

            VStack(alignment: .leading, spacing: 4) {
                Label("Copied: \(PastabilityDateFormat.fullStamp(item.createdAt))", systemImage: "clock")
                if item.pasteCount > 0 {
                    Label("Last reused: \(PastabilityDateFormat.cardStamp(item.lastUsedAt)) (×\(item.pasteCount))", systemImage: "arrow.2.squarepath")
                }
                if let app = item.sourceAppName {
                    Label("From: \(app) · \(item.textContent.count) chars · \(item.wordCount) words", systemImage: "app.badge")
                }
            }
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))

            // Tags editor row
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    TextField("Add tag (e.g. Work, Receipt)…", text: $controller.newTagDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11.5))
                        .onSubmit { commitTag() }
                    Button("Tag") { commitTag() }
                        .font(.system(size: 11, weight: .bold))
                }
                if !item.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(item.tags, id: \.self) { tag in
                                HStack(spacing: 4) {
                                    Text("#\(tag)")
                                    Button {
                                        controller.removeTag(tag, from: item.id)
                                    } label: {
                                        Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(PastabilityTheme.cobaltLabel)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(PastabilityTheme.cobaltLabel.opacity(0.14), in: Capsule())
                            }
                        }
                    }
                }
            }

            // Main Content Viewer / Editor
            inspectorBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Primary Action Footer
            if controller.isEditingSelectedClip {
                Button {
                    controller.saveEdits(for: item.id)
                } label: {
                    Label("Save Changes", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.studioPaper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(PastabilityTheme.emeraldMint, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 7) {
                    HStack(spacing: 8) {
                        Button {
                            controller.copyBackItem(item)
                        } label: {
                            Label("Copy Back", systemImage: "doc.on.doc.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(PastabilityTheme.cobaltLabel, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)

                        Button {
                            controller.pasteItem(item)
                        } label: {
                            Label("Paste ↩", systemImage: "arrow.turn.down.left")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(PastabilityTheme.archivalInk, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 6) {
                        Button {
                            controller.showingSmartActions = true
                        } label: {
                            Label("Smart ⌘K", systemImage: "wand.and.stars")
                                .font(.system(size: 11, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)

                        Button {
                            controller.enqueueItem(item.id)
                        } label: {
                            Label("+ Queue", systemImage: "list.number")
                                .font(.system(size: 11, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)

                        Button {
                            controller.deleteItem(item)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.shearCrimson)
                                .frame(width: 34, height: 28)
                                .background(PastabilityTheme.subtleSurface(for: scheme), in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(PastabilityTheme.chromeSurface(for: scheme))
    }

    private func commitTag() {
        controller.addTag(controller.newTagDraft, to: [item.id])
        controller.newTagDraft = ""
    }

    @ViewBuilder
    private var inspectorBody: some View {
        if controller.isEditingSelectedClip {
            TextEditor(text: $controller.editBodyDraft)
                .font(.system(size: 12.5, design: item.kind == .code ? .monospaced : .default))
                .padding(6)
                .background(PastabilityTheme.cardSurface(for: scheme), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(PastabilityTheme.cobaltLabel, lineWidth: 1.5))
        } else {
            switch item.kind {
            case .color:
                if let c = item.parsedColor {
                    VStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(red: c.red, green: c.green, blue: c.blue, opacity: c.alpha))
                            .frame(height: 120)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PastabilityTheme.strongBorder(for: scheme), lineWidth: 1.5))
                        colorRow("HEX", c.hexString)
                        colorRow("RGB", c.rgbString)
                        colorRow("HSL", c.hslString)
                        Spacer()
                    }
                }
            case .image, .screenshot:
                VStack(alignment: .leading, spacing: 10) {
                    if let fileName = item.imageFileName, let img = controller.cachedImage(for: fileName) {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: 220)
                            .background(PastabilityTheme.cardSurface(for: scheme))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(PastabilityTheme.border(for: scheme), lineWidth: 1))
                    }
                    if let ocr = item.ocrText, !ocr.isEmpty {
                        HStack {
                            Label("EXTRACTED OCR TEXT", systemImage: "text.viewfinder")
                                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                                .foregroundStyle(PastabilityTheme.cobaltLabel)
                            Spacer()
                            Button("Copy OCR") {
                                controller.copyOnlyString(ocr, label: "Copied OCR text")
                            }
                            .font(.system(size: 10.5, weight: .bold))
                        }
                        ScrollView {
                            Text(ocr)
                                .font(.system(size: 12))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                        }
                        .background(PastabilityTheme.cardSurface(for: scheme), in: RoundedRectangle(cornerRadius: 8))
                    }
                    Spacer(minLength: 0)
                }
            case .code:
                ScrollView([.vertical, .horizontal]) {
                    Text(PastabilityTheme.highlightedAttributedString(for: item.textContent, scheme: scheme, fontSize: 12))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .background(PastabilityTheme.cardSurface(for: scheme), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(PastabilityTheme.border(for: scheme), lineWidth: 1))
            case .file:
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(item.filePaths, id: \.self) { path in
                            HStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                    .resizable()
                                    .frame(width: 20, height: 20)
                                Text(URL(fileURLWithPath: path).lastPathComponent)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                Button("Reveal") {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                                }
                                .font(.system(size: 10.5, weight: .bold))
                            }
                            .padding(8)
                            .background(PastabilityTheme.cardSurface(for: scheme), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            default:
                ScrollView {
                    Text(item.textContent)
                        .font(.system(size: 12.5))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .background(PastabilityTheme.cardSurface(for: scheme), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(PastabilityTheme.border(for: scheme), lineWidth: 1))
            }
        }
    }

    private func colorRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10.5, weight: .black, design: .monospaced))
                .foregroundStyle(PastabilityTheme.secondaryText(for: scheme))
                .frame(width: 36, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .textSelection(.enabled)
            Spacer()
            Button("Copy") { controller.copyOnlyString(value, label: "Copied \(value)") }
                .font(.system(size: 10.5, weight: .bold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PastabilityTheme.cardSurface(for: scheme), in: RoundedRectangle(cornerRadius: 8))
    }
}
