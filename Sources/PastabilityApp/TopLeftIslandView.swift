import AppKit
import PastabilityCore
import SwiftUI
import UniformTypeIdentifiers

struct TopLeftIslandView: View {
    @Bindable var controller: PastabilityController
    let onRequestExpand: (Bool) -> Void
    let onRequestCollapse: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool

    private var anim: Animation? {
        reduceMotion ? nil : PastabilityMotion.fluid
    }

    private var matches: [SearchMatch] {
        controller.filteredMatches
    }

    private var selectedMatch: SearchMatch? {
        if let id = controller.selectedItemID, let found = matches.first(where: { $0.item.id == id }) {
            return found
        }
        return matches.first
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if controller.islandIsExpanded {
                expandedMachineChassis
            } else {
                collapsedLogoBadge
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .preferredColorScheme(.dark)
        .onDrop(of: [.fileURL], isTargeted: $controller.isDropTargeted) { providers in
            handleFileDrop(providers: providers)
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
    }

    // MARK: - 1. Logo-Sized Top-Left Trigger (38×38 — blocks NOTHING!)

    private var collapsedLogoBadge: some View {
        Button {
            onRequestExpand(true)
        } label: {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(
                                controller.isDropTargeted ? PastabilityTheme.cobaltLabel : Color.white.opacity(0.20),
                                lineWidth: controller.isDropTargeted ? 2 : 1
                            )
                    )

                if let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 26, height: 26)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if !controller.pasteQueue.isEmpty {
                    Text("\(controller.pasteQueue.count)")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 0.5)
                        .background(PastabilityTheme.craftOrange, in: Capsule())
                        .overlay(Capsule().stroke(Color.black, lineWidth: 1))
                        .offset(x: 1, y: 1)
                } else if case .processing = controller.activityState {
                    Circle()
                        .fill(PastabilityTheme.craftOrange)
                        .frame(width: 7, height: 7)
                        .overlay(Circle().stroke(Color.black, lineWidth: 1.2))
                        .offset(x: -1, y: -1)
                } else if case .completed = controller.activityState {
                    Circle()
                        .fill(PastabilityTheme.emeraldMint)
                        .frame(width: 7, height: 7)
                        .overlay(Circle().stroke(Color.black, lineWidth: 1.2))
                        .offset(x: -1, y: -1)
                }
            }
            .frame(width: 32, height: 32)
            .shadow(color: .black.opacity(0.60), radius: 5, x: 0, y: 2)
            .padding(6)
        }
        .buttonStyle(.plain)
        .help("Pastability — Hover, click, or drop files (⌃⌘V)")
    }

    // MARK: - 2. Expanded Pure-Black Machine-Craft Chassis

    private var expandedMachineChassis: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                brandHeroHeader
                workspacesBar
                searchAndFiltersBand

                // Quick inline composers (New Workspace / Quick Scratchpad Note)
                if controller.showingNewWorkspaceComposer {
                    newWorkspaceInlineBar
                }
                if controller.showingQuickNoteComposer {
                    quickNoteInlineBar
                }

                Rectangle()
                    .fill(Color.white.opacity(0.09))
                    .frame(height: 1)

                if controller.islandTab == .history {
                    machineCraftScrollDrum
                } else {
                    snippetsGallery
                }

                // Clean slim interactive Drop & Action Footer Dock
                dropVaultFooterDock
            }

            floatingBottomTray

            if controller.isDropTargeted {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black.opacity(0.90))
                    .overlay(
                        VStack(spacing: 10) {
                            if let icon = NSApp.applicationIconImage {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 48, height: 48)
                            }
                            Text("DROP INTO PASTABILITY VAULT")
                                .font(.system(size: 12.5, weight: .black, design: .monospaced))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                            Text("Files, folders, and images stay staged for instant drag-out")
                                .font(.system(size: 11))
                                .foregroundStyle(PastabilityTheme.warmDeskMauve)
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                            .foregroundStyle(PastabilityTheme.cobaltLabel)
                    )
                    .padding(6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                DogEarCardShape(cornerRadius: 20, foldSize: 20)
                    .fill(Color.black)
                DogEarFoldTriangle(foldSize: 20)
                    .fill(PastabilityTheme.craftOrange)
                DogEarCardShape(cornerRadius: 20, foldSize: 20)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1.2)
            }
        )
        .clipShape(DogEarCardShape(cornerRadius: 20, foldSize: 20))
        .shadow(color: .black.opacity(0.72), radius: 10, x: 0, y: 5)
        .padding(10)
        .background(islandKeyboardShortcuts)
    }

    // MARK: - Band 1: Spacious Logo-Hero Header (ZERO text crowding!)

    private var brandHeroHeader: some View {
        HStack(spacing: 10) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 32, height: 32)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Pastability")
                        .font(.system(size: 15.5, weight: .black))
                        .tracking(-0.4)
                        .foregroundStyle(PastabilityTheme.studioPaper)
                        .fixedSize()
                    // Signature Shear Crimson dash from our logo mark
                    RoundedRectangle(cornerRadius: 2)
                        .fill(PastabilityTheme.shearCrimson)
                        .frame(width: 12, height: 4)
                }

                Group {
                    switch controller.activityState {
                    case .processing(let label, _):
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini).scaleEffect(0.55)
                            Text(label.uppercased())
                                .foregroundStyle(PastabilityTheme.craftOrange)
                        }
                    case .completed(let label, _):
                        Text("✓ \(label.uppercased())")
                            .foregroundStyle(PastabilityTheme.emeraldMint)
                    case .idle:
                        let ws = controller.activeWorkspace?.name.uppercased() ?? "ALL WORKSPACES"
                        Text("\(matches.count) SHOWN · \(ws)")
                            .foregroundStyle(PastabilityTheme.warmDeskMauve)
                    }
                }
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            HStack(spacing: 5) {
                headerIconButton(
                    symbol: "text.viewfinder",
                    tint: PastabilityTheme.craftOrange,
                    help: "Extract Screen Text via Vision OCR (⌃⌘T)"
                ) {
                    controller.triggerInteractiveScreenOCR()
                }

                headerIconButton(
                    symbol: "square.and.pencil",
                    tint: controller.showingQuickNoteComposer ? PastabilityTheme.archivalInk : PastabilityTheme.studioPaper.opacity(0.82),
                    fillColor: controller.showingQuickNoteComposer ? PastabilityTheme.studioPaper : Color.white.opacity(0.08),
                    help: "New Quick Scratchpad Note"
                ) {
                    withAnimation(anim) { controller.showingQuickNoteComposer.toggle() }
                }

                headerIconButton(
                    symbol: controller.islandPinnedOpen ? "pin.fill" : "pin",
                    tint: controller.islandPinnedOpen ? PastabilityTheme.craftOrange : PastabilityTheme.studioPaper.opacity(0.82),
                    fillColor: controller.islandPinnedOpen ? Color.white.opacity(0.16) : Color.white.opacity(0.08),
                    help: controller.islandPinnedOpen ? "Unpin Island" : "Keep Island Pinned Open"
                ) {
                    withAnimation(anim) { controller.islandPinnedOpen.toggle() }
                }

                headerIconButton(
                    symbol: "arrow.up.left.and.arrow.down.right",
                    tint: PastabilityTheme.studioPaper.opacity(0.82),
                    help: "Open Full Carousel & Grid Studio"
                ) {
                    onRequestCollapse()
                    controller.onToggleFullGallery?()
                }

                headerIconButton(
                    symbol: "gearshape",
                    tint: PastabilityTheme.studioPaper.opacity(0.82),
                    help: "Preferences"
                ) {
                    controller.onOpenPreferences?()
                }
            }
            .padding(.trailing, 14) // Clear of top-right orange dog-ear fold
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func headerIconButton(
        symbol: String,
        tint: Color,
        fillColor: Color = Color.white.opacity(0.08),
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(fillColor, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Band 2: Workspaces & Deck/Snippets Bar

    private var workspacesBar: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    workspaceChip(
                        title: "All",
                        dotColor: (controller.islandTab == .history && controller.activeWorkspaceID == nil) ? PastabilityTheme.cobaltLabel : PastabilityTheme.studioPaper,
                        active: controller.islandTab == .history && controller.activeWorkspaceID == nil
                    ) {
                        withAnimation(anim) {
                            controller.islandTab = .history
                            controller.activeWorkspaceID = nil
                        }
                    }

                    ForEach(controller.workspaces) { ws in
                        let c = colorFromHex(ws.accentHex)
                        let count = controller.countInWorkspace(ws.id)
                        workspaceChip(
                            title: count > 0 ? "\(ws.name) \(count)" : ws.name,
                            dotColor: c,
                            active: controller.islandTab == .history && controller.activeWorkspaceID == ws.id
                        ) {
                            withAnimation(anim) {
                                controller.islandTab = .history
                                controller.activeWorkspaceID = ws.id
                            }
                        }
                        .contextMenu {
                            Button("Delete Workspace \"\(ws.name)\"", role: .destructive) {
                                withAnimation(anim) { controller.deleteWorkspace(ws) }
                            }
                        }
                    }

                    Button {
                        withAnimation(anim) { controller.showingNewWorkspaceComposer.toggle() }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(PastabilityTheme.warmDeskMauve)
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.07), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Create new Workspace")
                }
            }

            Button {
                withAnimation(anim) {
                    controller.islandTab = (controller.islandTab == .snippets) ? .history : .snippets
                }
            } label: {
                Label("Snippets", systemImage: "text.badge.star")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(controller.islandTab == .snippets ? PastabilityTheme.archivalInk : PastabilityTheme.craftOrange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(
                        Capsule().fill(controller.islandTab == .snippets ? PastabilityTheme.craftOrange : PastabilityTheme.craftOrange.opacity(0.14))
                    )
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private func workspaceChip(title: String, dotColor: Color, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 10.5, weight: .bold))
                    .fixedSize()
            }
            .foregroundStyle(active ? PastabilityTheme.archivalInk : PastabilityTheme.studioPaper.opacity(0.78))
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule()
                    .fill(active ? PastabilityTheme.studioPaper : Color(red: 20/255, green: 20/255, blue: 24/255))
            )
        }
        .buttonStyle(.plain)
    }

    private var newWorkspaceInlineBar: some View {
        HStack(spacing: 6) {
            TextField("Workspace name (e.g. Client, Research)…", text: $controller.newWorkspaceName)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(PastabilityTheme.obsidianCard, in: RoundedRectangle(cornerRadius: 7))
                .onSubmit { commitNewWorkspace() }

            HStack(spacing: 4) {
                ForEach(["#2473D8", "#E87E24", "#C9372C", "#2EC47A"], id: \.self) { hex in
                    Button {
                        controller.newWorkspaceColorHex = hex
                    } label: {
                        Circle()
                            .fill(colorFromHex(hex))
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(Color.white, lineWidth: controller.newWorkspaceColorHex == hex ? 2 : 0))
                    }
                    .buttonStyle(.plain)
                }
            }

            Button("Add") { commitNewWorkspace() }
                .font(.system(size: 10.5, weight: .black))
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(PastabilityTheme.studioPaper, in: Capsule())
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private func commitNewWorkspace() {
        controller.createWorkspace(name: controller.newWorkspaceName, accentHex: controller.newWorkspaceColorHex)
        controller.newWorkspaceName = ""
        withAnimation(anim) { controller.showingNewWorkspaceComposer = false }
    }

    private var quickNoteInlineBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Quick note title (optional)", text: $controller.quickNoteTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))

            TextEditor(text: $controller.quickNoteBody)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .frame(height: 58)
                .padding(5)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))

            HStack {
                Text("Saves to \(controller.activeWorkspace?.name ?? "All")")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(PastabilityTheme.warmDeskMauve)
                Spacer()
                Button("Cancel") {
                    withAnimation(anim) { controller.showingQuickNoteComposer = false }
                }
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(PastabilityTheme.warmDeskMauve)
                .buttonStyle(.plain)

                Button("Save Note") {
                    controller.createQuickNote(title: controller.quickNoteTitle, body: controller.quickNoteBody)
                    controller.quickNoteTitle = ""
                    controller.quickNoteBody = ""
                    withAnimation(anim) { controller.showingQuickNoteComposer = false }
                }
                .font(.system(size: 10.5, weight: .black))
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(PastabilityTheme.studioPaper, in: Capsule())
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(PastabilityTheme.obsidianCard, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(PastabilityTheme.cobaltLabel.opacity(0.55), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    // MARK: - Band 3: Search & Single-Row Type Chips

    private var searchAndFiltersBand: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.cobaltLabel)

                    TextField(
                        controller.islandTab == .history ? "Search keywords, OCR, app:, tag:…" : "Search snippets…",
                        text: $controller.searchQuery
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(PastabilityTheme.studioPaper)
                    .focused($searchFocused)
                    .onSubmit {
                        if controller.islandTab == .history, let item = selectedMatch?.item {
                            controller.pasteItem(item)
                        } else if controller.islandTab == .snippets, let first = controller.filteredSnippets.first {
                            controller.useSnippet(first)
                        }
                    }

                    if !controller.searchQuery.isEmpty {
                        Button {
                            withAnimation(anim) { controller.searchQuery = "" }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(PastabilityTheme.warmDeskMauve)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(PastabilityTheme.obsidianCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(searchFocused ? PastabilityTheme.cobaltLabel : Color.white.opacity(0.10), lineWidth: 1.2)
                        )
                )

                if controller.islandTab == .history {
                    Menu {
                        Section("Time Range") {
                            ForEach(DateRangeFilter.allCases) { r in
                                Button {
                                    withAnimation(anim) { controller.dateRange = r }
                                } label: {
                                    HStack {
                                        Text(r.displayName)
                                        if controller.dateRange == r { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        }
                        Section("Sort Order") {
                            ForEach(ClipSortOrder.allCases) { o in
                                Button {
                                    withAnimation(anim) { controller.sortOrder = o }
                                } label: {
                                    HStack {
                                        Text(o.displayName)
                                        if controller.sortOrder == o { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        }
                        Divider()
                        Button(controller.isSelectionMode ? "Exit Multi-Select" : "Multi-Select Clips") {
                            withAnimation(anim) {
                                if controller.isSelectionMode { controller.clearSelection() }
                                else { controller.isSelectionMode = true }
                            }
                        }
                        Divider()
                        Button("Clear Older Than 7 Days") {
                            withAnimation(anim) { controller.clearUnpinnedHistory(olderThanDays: 7) }
                        }
                        Button("Clear All Unpinned", role: .destructive) {
                            withAnimation(anim) { controller.clearUnpinnedHistory(olderThanDays: nil) }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(controller.dateRange != .allTime || controller.isSelectionMode ? PastabilityTheme.craftOrange : PastabilityTheme.studioPaper.opacity(0.78))
                            .frame(width: 30, height: 30)
                            .background(PastabilityTheme.obsidianCard, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                    }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 30, height: 30)
                .help("Time filter, sort, multi-select & clear")
                } else {
                    Button {
                        withAnimation(anim) { controller.showingNewSnippetComposer.toggle() }
                    } label: {
                        Image(systemName: controller.showingNewSnippetComposer ? "xmark" : "plus")
                            .font(.system(size: 12.5, weight: .black))
                            .foregroundStyle(.black)
                            .frame(width: 30, height: 30)
                            .background(PastabilityTheme.studioPaper, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)

            if controller.islandTab == .history {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        typeChip("All", active: controller.selectedFilter == nil && !controller.pinnedOnly) {
                            withAnimation(anim) {
                                controller.selectedFilter = nil
                                controller.pinnedOnly = false
                            }
                        }
                        typeChip("Pinned", symbol: "pin.fill", active: controller.pinnedOnly) {
                            withAnimation(anim) {
                                controller.pinnedOnly.toggle()
                                if controller.pinnedOnly { controller.selectedFilter = nil }
                            }
                        }
                        ForEach(ClipKind.allCases) { kind in
                            typeChip(kind.displayName, symbol: kind.symbolName, active: controller.selectedFilter == kind) {
                                withAnimation(anim) {
                                    controller.pinnedOnly = false
                                    controller.selectedFilter = (controller.selectedFilter == kind) ? nil : kind
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.trailing, 14)
                }
                .mask(
                    HStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 24)
                    }
                )
            }
        }
        .padding(.bottom, 9)
    }

    private func typeChip(_ title: String, symbol: String? = nil, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .fixedSize()
            }
            .foregroundStyle(active ? PastabilityTheme.archivalInk : PastabilityTheme.studioPaper.opacity(0.68))
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(active ? PastabilityTheme.studioPaper : PastabilityTheme.obsidianCard)
                    .overlay(Capsule().stroke(active ? PastabilityTheme.craftOrange : Color.white.opacity(0.08), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. PRECISION "MACHINE CRAFT" SCROLL DRUM (Zero-Freeze, Big Center Focal Bay!)

    @ViewBuilder
    private var machineCraftScrollDrum: some View {
        if matches.isEmpty {
            VStack(spacing: 10) {
                if let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 46, height: 46)
                        .opacity(0.75)
                }
                Text(controller.searchQuery.isEmpty
                     ? "Empty \(controller.activeWorkspace?.name ?? "Vault")"
                     : "No clips match \"\(controller.searchQuery)\"")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PastabilityTheme.studioPaper)
                Text("Copy anything or drop files/images directly here.")
                    .font(.system(size: 11))
                    .foregroundStyle(PastabilityTheme.warmDeskMauve)
                if controller.selectedFilter != nil || controller.pinnedOnly || controller.dateRange != .allTime || !controller.searchQuery.isEmpty || controller.activeWorkspaceID != nil {
                    Button("Show All Clips") {
                        withAnimation(anim) {
                            controller.searchQuery = ""
                            controller.selectedFilter = nil
                            controller.pinnedOnly = false
                            controller.dateRange = .allTime
                            controller.activeWorkspaceID = nil
                        }
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(PastabilityTheme.craftOrange)
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ZStack {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 14) {
                            ForEach(matches, id: \.item.id) { match in
                                let isReduce = reduceMotion
                                MachineCraftCard(
                                    match: match,
                                    controller: controller,
                                    isExpandedInline: controller.islandExpandedClipID == match.item.id,
                                    isMultiSelected: controller.selectedIDs.contains(match.item.id),
                                    onSelectAndCenter: {
                                        withAnimation(anim) {
                                            proxy.scrollTo(match.item.id, anchor: .center)
                                        }
                                    }
                                )
                                .id(match.item.id)
                                // Pure GPU-composited continuous machine-drum focus curve:
                                // Focal bay sits cleanly at 38% from top so hero card + receding next cards are BOTH immediately visible!
                                .visualEffect { content, geometry in
                                    let frame = geometry.frame(in: .scrollView)
                                    let viewportH = max(geometry.bounds(of: .scrollView)?.height ?? 380, 180)
                                    let focalY = viewportH * 0.38
                                    let delta = frame.midY - focalY
                                    let maxRange = viewportH * 0.56
                                    let norm = max(-1.0, min(1.0, delta / maxRange))
                                    let cosineFocus = 0.5 * (1.0 + cos(norm * .pi))
                                    let focus = pow(cosineFocus, 1.35)
                                    let scale = isReduce ? 1.0 : (0.72 + 0.30 * focus)
                                    let opacity = isReduce ? 1.0 : (0.34 + 0.66 * focus)
                                    let tilt = isReduce ? 0.0 : (-norm * 14.0)

                                    return content
                                        .scaleEffect(x: scale, y: scale, anchor: .center)
                                        .opacity(opacity)
                                        .rotation3DEffect(
                                            .degrees(tilt),
                                            axis: (x: 1, y: 0, z: 0),
                                            perspective: 0.54
                                        )
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    // Balanced top/bottom margins: zero dead void at top, smooth center scroll for first & last clips!
                    .contentMargins(.top, 36, for: .scrollContent)
                    .contentMargins(.bottom, 130, for: .scrollContent)
                }

                // Pure-black atmospheric edge vignettes
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black, Color.black.opacity(0.55), Color.black.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 30)
                    Spacer()
                    LinearGradient(
                        colors: [Color.black.opacity(0), Color.black.opacity(0.75), Color.black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 58)
                }
                .allowsHitTesting(false)

                // Precision Machine-Craft Vernier Calibration Rails aligned cleanly with 38% focal bay
                GeometryReader { geo in
                    HStack {
                        vernierRail(isLeft: true)
                        Spacer()
                        vernierRail(isLeft: false)
                    }
                    .position(x: geo.size.width * 0.5, y: geo.size.height * 0.38)
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func vernierRail(isLeft: Bool) -> some View {
        VStack(spacing: 7) {
            ForEach(-6...6, id: \.self) { tick in
                let isCenter = tick == 0
                let isMajor = tick % 3 == 0
                RoundedRectangle(cornerRadius: 1)
                    .fill(
                        isCenter ? PastabilityTheme.craftOrange :
                            (isMajor ? Color.white.opacity(0.32) : Color.white.opacity(0.12))
                    )
                    .frame(width: isCenter ? 10 : (isMajor ? 6 : 3.5), height: isCenter ? 2.5 : 1)
                    .frame(width: 12, alignment: isLeft ? .leading : .trailing)
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: - 4. Slim Interactive File Drop Vault Footer Dock

    private var dropVaultFooterDock: some View {
        HStack(spacing: 8) {
            Button {
                controller.openFilePickerAndStage()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.cobaltLabel)
                    Text("Drop files/images anywhere or click to stage…")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(PastabilityTheme.warmDeskMauve)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Text("⌃⌘V · ⌘K")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(PastabilityTheme.warmDeskMauve.opacity(0.65))
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(red: 10/255, green: 10/255, blue: 12/255))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
        }
    }

    // MARK: - Snippets Library Tab

    private var snippetsGallery: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if controller.showingNewSnippetComposer {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("NEW DYNAMIC SNIPPET")
                            .font(.system(size: 9.5, weight: .black, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.craftOrange)

                        HStack(spacing: 6) {
                            TextField("Snippet name", text: $controller.newSnippetTitle)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12, weight: .semibold))
                                .padding(7)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))

                            TextField("/shortcut", text: $controller.newSnippetKeyword)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11.5, design: .monospaced))
                                .frame(width: 92)
                                .padding(7)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                        }

                        TextEditor(text: $controller.newSnippetBody)
                            .font(.system(size: 12, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .frame(height: 74)
                            .padding(6)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                        HStack(spacing: 4) {
                            ForEach(["{{date}}", "{{time}}", "{{uuid}}", "{{clipboard}}"], id: \.self) { token in
                                Button(token) { controller.newSnippetBody += token }
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(PastabilityTheme.studioPaper)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.10), in: Capsule())
                                    .buttonStyle(.plain)
                            }
                            Spacer()
                            Button("Save") {
                                controller.createSnippet(
                                    title: controller.newSnippetTitle,
                                    keyword: controller.newSnippetKeyword,
                                    body: controller.newSnippetBody
                                )
                                controller.newSnippetTitle = ""
                                controller.newSnippetKeyword = ""
                                controller.newSnippetBody = ""
                                withAnimation(anim) { controller.showingNewSnippetComposer = false }
                            }
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(PastabilityTheme.studioPaper, in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(11)
                    .background(PastabilityTheme.obsidianCard, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PastabilityTheme.craftOrange.opacity(0.55), lineWidth: 1))
                }

                ForEach(controller.filteredSnippets) { snippet in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(snippet.title)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                                .lineLimit(1)
                            if !snippet.keyword.isEmpty {
                                Text(snippet.keyword)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(PastabilityTheme.craftOrange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(PastabilityTheme.craftOrange.opacity(0.16), in: Capsule())
                                    .fixedSize()
                            }
                            Spacer(minLength: 4)
                            Button("Copy") { controller.useSnippet(snippet, copyOnly: true) }
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(PastabilityTheme.cobaltLabel, in: Capsule())
                                .buttonStyle(.plain)
                            Button("Paste") { controller.useSnippet(snippet, copyOnly: false) }
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(PastabilityTheme.studioPaper, in: Capsule())
                                .buttonStyle(.plain)
                            Button {
                                withAnimation(anim) { controller.deleteSnippet(snippet) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(PastabilityTheme.warmDeskMauve)
                            }
                            .buttonStyle(.plain)
                        }
                        Text(snippet.body)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.warmDeskMauve)
                            .lineLimit(3)
                    }
                    .padding(12)
                    .background(PastabilityTheme.obsidianCard, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.09), lineWidth: 1))
                }
            }
            .padding(14)
        }
    }

    // MARK: - Floating Bottom Tray

    private var floatingBottomTray: some View {
        VStack(spacing: 6) {
            if let undo = controller.latestUndo {
                HStack(spacing: 10) {
                    Text(undo.label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PastabilityTheme.studioPaper)
                        .lineLimit(1)
                    Spacer()
                    Button("Undo ⌘Z") {
                        withAnimation(anim) { controller.undoLastDelete() }
                    }
                    .font(.system(size: 10.5, weight: .black, design: .monospaced))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(PastabilityTheme.craftOrange, in: Capsule())
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PastabilityTheme.obsidianElevated, in: Capsule())
                .overlay(Capsule().stroke(PastabilityTheme.craftOrange.opacity(0.65), lineWidth: 1.2))
            }

            if controller.isSelectionMode || !controller.selectedIDs.isEmpty {
                HStack(spacing: 7) {
                    Text("\(controller.selectedIDs.count)")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.cobaltLabel)
                    Button("All") { withAnimation(anim) { controller.selectAllVisible() } }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.75))
                        .buttonStyle(.plain)
                    Spacer()
                    Button("Merge") { controller.copyMergedSelection() }
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(PastabilityTheme.cobaltLabel, in: Capsule())
                        .buttonStyle(.plain)
                        .disabled(controller.selectedIDs.isEmpty)
                    Button("+Queue") { withAnimation(anim) { controller.enqueueSelected() } }
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.studioPaper)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.14), in: Capsule())
                        .buttonStyle(.plain)
                        .disabled(controller.selectedIDs.isEmpty)
                    Button("Delete") { withAnimation(anim) { controller.deleteSelected() } }
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(PastabilityTheme.shearCrimson, in: Capsule())
                        .buttonStyle(.plain)
                        .disabled(controller.selectedIDs.isEmpty)
                    Button { withAnimation(anim) { controller.clearSelection() } } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(PastabilityTheme.warmDeskMauve)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PastabilityTheme.obsidianElevated, in: Capsule())
                .overlay(Capsule().stroke(PastabilityTheme.cobaltLabel.opacity(0.75), lineWidth: 1.2))
            }

            if !controller.pasteQueue.isEmpty {
                HStack(spacing: 8) {
                    Label("Queue (\(controller.pasteQueue.count))", systemImage: "list.number")
                        .font(.system(size: 10.5, weight: .black, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.craftOrange)
                    if let next = controller.queuedClips.first {
                        Text(next.title)
                            .font(.system(size: 10.5))
                            .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.75))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Paste Next ⌃⌘B") {
                        withAnimation(anim) { controller.pasteNextFromQueue() }
                    }
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(PastabilityTheme.craftOrange, in: Capsule())
                    .buttonStyle(.plain)
                    Button {
                        withAnimation(anim) { controller.clearQueue() }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(PastabilityTheme.warmDeskMauve)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PastabilityTheme.obsidianElevated, in: Capsule())
                .overlay(Capsule().stroke(PastabilityTheme.craftOrange.opacity(0.65), lineWidth: 1.2))
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 42)
    }

    // MARK: - Helpers

    private func colorFromHex(_ hex: String) -> Color {
        if let c = ClipClassifier.parseColor(hex) {
            return Color(red: c.red, green: c.green, blue: c.blue, opacity: c.alpha)
        }
        return PastabilityTheme.cobaltLabel
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var found = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            found = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL? = if let data = item as? Data {
                    URL(dataRepresentation: data, relativeTo: nil)
                } else if let direct = item as? URL {
                    direct
                } else {
                    nil
                }
                if let url {
                    Task { @MainActor in
                        controller.ingestDroppedURLs([url])
                        onRequestExpand(false)
                    }
                }
            }
        }
        return found
    }

    private var islandKeyboardShortcuts: some View {
        Group {
            Button("") {
                if let item = selectedMatch?.item { controller.copyBackItem(item) }
            }
            .keyboardShortcut("c", modifiers: .command)
            Button("") {
                if selectedMatch != nil { controller.showingSmartActions = true }
            }
            .keyboardShortcut("k", modifiers: .command)
            Button("") {
                if controller.latestUndo != nil {
                    withAnimation(anim) { controller.undoLastDelete() }
                }
            }
            .keyboardShortcut("z", modifiers: .command)
            Button("") { onRequestCollapse() }
                .keyboardShortcut(.escape, modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
    }
}

// MARK: - Zero-Freeze Machine-Craft Card (Clean Typography, Zero Hover-Reflow!)

private struct MachineCraftCard: View {
    let match: SearchMatch
    @Bindable var controller: PastabilityController
    let isExpandedInline: Bool
    let isMultiSelected: Bool
    let onSelectAndCenter: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: ClipItem { match.item }
    private var wasJustCopied: Bool { controller.recentlyCopiedID == item.id }
    private var isSensitive: Bool { controller.isClipSensitive(item) && !controller.revealedSecretIDs.contains(item.id) }
    private var showingQR: Bool { controller.qrPreviewClipID == item.id }
    private var queuePos: Int? { controller.pasteQueue.firstIndex(of: item.id).map { $0 + 1 } }
    private var assignedWorkspace: WorkspaceItem? { controller.workspace(for: item.workspaceID) }

    private var cardShape: DogEarCardShape { DogEarCardShape(cornerRadius: 14, foldSize: 16) }
    private var foldAccent: Color { PastabilityTheme.foldColor(for: item, isSelected: isMultiSelected || isExpandedInline) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Row 1: Crisp Non-Clipping Metadata Header (padded clear of top-right 16px dog-ear!)
            HStack(spacing: 6) {
                if controller.isSelectionMode || isMultiSelected {
                    Button {
                        controller.toggleSelection(for: item.id)
                    } label: {
                        Image(systemName: isMultiSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 13))
                            .foregroundStyle(isMultiSelected ? PastabilityTheme.cobaltLabel : PastabilityTheme.warmDeskMauve)
                    }
                    .buttonStyle(.plain)
                }

                if let appIcon = controller.appIcon(for: item.sourceBundleID) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 15, height: 15)
                } else {
                    Image(systemName: item.kind.symbolName)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.badgeColor(for: item.kind))
                }

                Text(item.sourceAppName ?? item.kind.displayName)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PastabilityTheme.studioPaper)
                    .lineLimit(1)

                if let ws = assignedWorkspace {
                    Text(ws.name)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.85))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.11), in: Capsule())
                        .fixedSize()
                }

                Spacer(minLength: 4)

                Text(PastabilityDateFormat.cardStamp(item.createdAt))
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(PastabilityTheme.warmDeskMauve)
                    .fixedSize()

                if item.pasteCount > 0 {
                    Text("×\(item.pasteCount)")
                        .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.cobaltLabel)
                        .fixedSize()
                }

                if let q = queuePos {
                    Text("#\(q)")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(PastabilityTheme.craftOrange, in: Capsule())
                        .fixedSize()
                }

                Button {
                    controller.togglePin(item)
                } label: {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10.5))
                        .foregroundStyle(item.isPinned ? PastabilityTheme.craftOrange : PastabilityTheme.warmDeskMauve.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
            .padding(.trailing, 18) // Guarantees zero collision with 16px dog-ear corner!

            // Row 2: Rich Multi-Format Content Preview
            cardContent

            // Row 3: Contextual Smart Chips (Secrets / JWT / Unix Epoch / Tags)
            contextualChipsRow

            // Optional Inline QR Code Handoff
            if showingQR, let qr = QRCodeGenerator.makeImage(from: item.textContent.isEmpty ? item.title : item.textContent, size: 148) {
                HStack(spacing: 12) {
                    Image(nsImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 108, height: 108)
                        .padding(6)
                        .background(PastabilityTheme.studioPaper, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("SCAN TO PHONE")
                            .font(.system(size: 10.5, weight: .black, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.craftOrange)
                        Text("Offline QR handoff straight from your Mac clipboard.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(PastabilityTheme.warmDeskMauve)
                        Button("Hide QR") { controller.qrPreviewClipID = nil }
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(PastabilityTheme.cobaltLabel)
                            .buttonStyle(.plain)
                    }
                }
                .padding(8)
                .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
            }

            // Optional Inline Expanded Tools
            if isExpandedInline {
                inlineExpandedTools
            }

            // Row 4: Stable, Always-Ready Precision Action Bar (Zero layout jump!)
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(wasJustCopied ? PastabilityTheme.emeraldMint : PastabilityTheme.shearCrimson)
                    .frame(width: 9, height: 4)

                Button {
                    controller.copyBackItem(item)
                } label: {
                    Label(wasJustCopied ? "Copied ✓" : "Copy", systemImage: wasJustCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(wasJustCopied ? PastabilityTheme.emeraldMint : PastabilityTheme.cobaltLabel)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    controller.pasteItem(item)
                } label: {
                    Text("Paste")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.archivalInk)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(PastabilityTheme.studioPaper, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    controller.selectedItemID = item.id
                    controller.showingSmartActions = true
                } label: {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.craftOrange)
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Smart Paste & 27 Transforms (⌘K)")

                if !item.textContent.isEmpty {
                    Button {
                        controller.qrPreviewClipID = showingQR ? nil : item.id
                    } label: {
                        Image(systemName: "qrcode")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(showingQR ? .black : PastabilityTheme.studioPaper.opacity(0.75))
                            .frame(width: 24, height: 24)
                            .background(showingQR ? PastabilityTheme.studioPaper : Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Show Offline QR Code")
                }

                // Assign Workspace Menu
                Menu {
                    Button("None (All Only)") { controller.assignWorkspace(nil, to: [item.id]) }
                    Divider()
                    ForEach(controller.workspaces) { ws in
                        Button {
                            controller.assignWorkspace(ws.id, to: [item.id])
                        } label: {
                            HStack {
                                Text(ws.name)
                                if item.workspaceID == ws.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "folder.badge.gearshape")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(assignedWorkspace != nil ? PastabilityTheme.cobaltLabel : PastabilityTheme.studioPaper.opacity(0.72))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 24, height: 24)
                .help("Move to Workspace")

                Button {
                    controller.enqueueItem(item.id)
                } label: {
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.75))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Add to Paste Queue (⌃⌘B)")

                Spacer()

                Button {
                    controller.deleteItem(item)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(PastabilityTheme.shearCrimson.opacity(0.9))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Delete (Undo ⌘Z)")
            }
        }
        .padding(13)
        .background(
            ZStack {
                cardShape
                    .fill(isExpandedInline ? PastabilityTheme.obsidianCardHover : PastabilityTheme.obsidianCard)
                DogEarFoldTriangle(foldSize: 16)
                    .fill(foldAccent)
                cardShape
                    .stroke(
                        isMultiSelected ? PastabilityTheme.cobaltLabel :
                            (wasJustCopied ? PastabilityTheme.emeraldMint :
                                (isExpandedInline ? PastabilityTheme.studioPaper.opacity(0.32) : Color.white.opacity(0.11))),
                        lineWidth: (isMultiSelected || wasJustCopied) ? 1.8 : 1.1
                    )
            }
        )
        .clipShape(cardShape)
        .shadow(color: .black.opacity(0.7), radius: 12, x: 0, y: 6)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            controller.pasteItem(item)
        }
        .onTapGesture(count: 1) {
            if NSEvent.modifierFlags.contains(.command) || controller.isSelectionMode {
                controller.toggleSelection(for: item.id)
            } else {
                onSelectAndCenter()
                withAnimation(reduceMotion ? nil : PastabilityMotion.fluid) {
                    controller.selectedItemID = item.id
                    controller.isEditingSelectedClip = false
                    controller.islandExpandedClipID = isExpandedInline ? nil : item.id
                }
            }
        }
        .onDrag {
            if let fileName = item.imageFileName {
                return NSItemProvider(contentsOf: controller.store.imageURL(for: fileName)) ?? NSItemProvider(object: item.title as NSString)
            }
            if let firstPath = item.filePaths.first {
                return NSItemProvider(contentsOf: URL(fileURLWithPath: firstPath)) ?? NSItemProvider(object: firstPath as NSString)
            }
            return NSItemProvider(object: (item.textContent.isEmpty ? item.title : item.textContent) as NSString)
        }
    }

    @ViewBuilder
    private var cardContent: some View {
        switch item.kind {
        case .image, .screenshot:
            VStack(alignment: .leading, spacing: 6) {
                if let fileName = item.imageFileName, let img = controller.cachedImage(for: fileName) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity, minHeight: 112, maxHeight: isExpandedInline ? 210 : 128)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))

                        HStack(spacing: 4) {
                            if let w = item.imageWidth, let h = item.imageHeight {
                                Text("\(w)×\(h)")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(PastabilityTheme.studioPaper)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Color.black.opacity(0.8), in: Capsule())
                            }
                            if let ocr = item.ocrText, !ocr.isEmpty {
                                Button {
                                    controller.copyOnlyString(ocr, label: "Copied OCR text")
                                } label: {
                                    Label("Copy OCR", systemImage: "text.viewfinder")
                                        .font(.system(size: 9, weight: .black, design: .monospaced))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(PastabilityTheme.craftOrange, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(6)
                    }
                }
                Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: .dark))
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(PastabilityTheme.studioPaper)
                    .lineLimit(1)
            }

        case .file:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    if let first = item.filePaths.first {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: first))
                            .resizable()
                            .frame(width: 40, height: 40)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: .dark))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            if let first = item.filePaths.first {
                                let ext = URL(fileURLWithPath: first).pathExtension.uppercased()
                                if !ext.isEmpty {
                                    Text(ext)
                                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(PastabilityTheme.studioPaper, in: RoundedRectangle(cornerRadius: 4))
                                }
                                if let sz = controller.formattedFileSize(at: first) {
                                    Text(sz).foregroundStyle(PastabilityTheme.cobaltLabel)
                                }
                            }
                        }
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    }
                    Spacer(minLength: 4)
                }

                if let first = item.filePaths.first {
                    HStack(spacing: 6) {
                        Button {
                            NSWorkspace.shared.open(URL(fileURLWithPath: first))
                        } label: {
                            Label("Open", systemImage: "arrow.up.forward.square")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Color.white.opacity(0.09), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: first)])
                        } label: {
                            Label("Finder", systemImage: "folder")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Color.white.opacity(0.09), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            controller.compressFileClipToZip(item)
                        } label: {
                            Label("Zip", systemImage: "doc.zipper")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.craftOrange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(PastabilityTheme.craftOrange.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            controller.copyOnlyString(first, label: "Copied path")
                        } label: {
                            Text("Path")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.warmDeskMauve)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Color.white.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

        case .color:
            if let c = item.parsedColor {
                VStack(alignment: .leading, spacing: 8) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(red: c.red, green: c.green, blue: c.blue, opacity: c.alpha))
                        .frame(height: 54)
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(PastabilityTheme.studioPaper.opacity(0.22), lineWidth: 1.2))
                    HStack(spacing: 5) {
                        quickColorPill(c.hexString)
                        quickColorPill(c.rgbString)
                        quickColorPill(c.hslString)
                    }
                }
            }

        case .code:
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    if let lang = item.codeLanguage {
                        Text(lang.uppercased())
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.craftOrange)
                    }
                    Spacer()
                    Text("\(item.textContent.split(whereSeparator: \.isNewline).count) LINES")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.warmDeskMauve.opacity(0.75))
                }
                Text(PastabilityTheme.highlightedAttributedString(
                    for: String(item.textContent.prefix(isExpandedInline ? 1200 : 260)),
                    scheme: .dark,
                    fontSize: 10.5
                ))
                .lineLimit(isExpandedInline ? 16 : 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9)
                .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 8))
            }

        case .link:
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(PastabilityTheme.keywordHighlighted(item.title, terms: match.highlightedTerms, scheme: .dark))
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(PastabilityTheme.cobaltLabel)
                        .lineLimit(1)
                    Text(PastabilityTheme.keywordHighlighted(item.textContent, terms: match.highlightedTerms, scheme: .dark))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.warmDeskMauve)
                        .lineLimit(isExpandedInline ? 4 : 2)
                }
                Spacer(minLength: 4)
                if let url = URL(string: item.textContent) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .frame(width: 26, height: 26)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Open URL")
                }
            }

        default:
            Text(PastabilityTheme.keywordHighlighted(item.textContent, terms: match.highlightedTerms, scheme: .dark))
                .font(.system(size: 12.5, weight: .medium))
                .lineSpacing(2.5)
                .foregroundStyle(PastabilityTheme.studioPaper.opacity(0.95))
                .lineLimit(isExpandedInline ? 16 : 4)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .blur(radius: isSensitive ? 6 : 0)
        }
    }

    private func quickColorPill(_ value: String) -> some View {
        Button {
            controller.copyOnlyString(value, label: "Copied \(value)")
        } label: {
            Text(value)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(PastabilityTheme.studioPaper)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Color.black.opacity(0.6), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var contextualChipsRow: some View {
        let trimmed = item.textContent.trimmingCharacters(in: .whitespacesAndNewlines)
        let isEpoch = SmartPasteEngine.isUnixTimestamp(trimmed)
        let hasSecret = controller.isClipSensitive(item)
        let isJWT = SmartPasteEngine.isJWT(trimmed)

        if hasSecret || isEpoch || isJWT || !item.tags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    if hasSecret {
                        Button {
                            if controller.revealedSecretIDs.contains(item.id) {
                                controller.revealedSecretIDs.remove(item.id)
                            } else {
                                controller.revealedSecretIDs.insert(item.id)
                            }
                        } label: {
                            Label(isSensitive ? "Reveal" : "Hide", systemImage: isSensitive ? "eye" : "eye.slash")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.craftOrange)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(PastabilityTheme.craftOrange.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            controller.copyOnlyString(SensitiveDataDetector.redact(item.textContent), label: "Copied masked")
                        } label: {
                            Label("Copy Masked", systemImage: "shield.lefthalf.filled")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.studioPaper)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.10), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if isJWT {
                        Button {
                            controller.copyOnlyString(SmartPasteEngine.decodeJWT(trimmed), label: "Decoded JWT")
                        } label: {
                            Label("Decode JWT", systemImage: "key.viewfinder")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.cobaltLabel)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(PastabilityTheme.cobaltLabel.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if isEpoch {
                        let readable = SmartPasteEngine.formatUnixTimestamp(trimmed).components(separatedBy: "\n").first ?? ""
                        Button {
                            controller.copyOnlyString(SmartPasteEngine.formatUnixTimestamp(trimmed), label: "Copied date")
                        } label: {
                            Label(readable.replacingOccurrences(of: "Local: ", with: ""), systemImage: "clock")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(PastabilityTheme.emeraldMint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(PastabilityTheme.emeraldMint.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(item.tags, id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(PastabilityTheme.warmDeskMauve)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(Color.black.opacity(0.55), in: Capsule())
                    }
                }
            }
        }
    }

    private var inlineExpandedTools: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)

            if controller.isEditingSelectedClip && controller.selectedItemID == item.id {
                TextEditor(text: $controller.editBodyDraft)
                    .font(.system(size: 11.5, design: item.kind == .code ? .monospaced : .default))
                    .scrollContentBackground(.hidden)
                    .frame(height: 82)
                    .padding(6)
                    .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(PastabilityTheme.cobaltLabel, lineWidth: 1))

                HStack {
                    Button("Cancel") { controller.isEditingSelectedClip = false }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PastabilityTheme.warmDeskMauve)
                        .buttonStyle(.plain)
                    Spacer()
                    Button("Save") { controller.saveEdits(for: item.id) }
                        .font(.system(size: 10.5, weight: .black))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(PastabilityTheme.emeraldMint, in: Capsule())
                        .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 6) {
                    Text(PastabilityDateFormat.fullStamp(item.createdAt))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(PastabilityTheme.warmDeskMauve)
                    Spacer()
                    if !item.textContent.isEmpty {
                        Button("Edit") { controller.beginEditing(item) }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(PastabilityTheme.studioPaper)
                            .buttonStyle(.plain)
                        Text("·").foregroundStyle(PastabilityTheme.warmDeskMauve.opacity(0.4))
                        Button("Save Snippet") { controller.saveClipAsSnippet(item) }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(PastabilityTheme.craftOrange)
                            .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 6) {
                    TextField("Add #tag…", text: $controller.newTagDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                        .onSubmit {
                            controller.addTag(controller.newTagDraft, to: [item.id])
                            controller.newTagDraft = ""
                        }
                    Button("Add") {
                        controller.addTag(controller.newTagDraft, to: [item.id])
                        controller.newTagDraft = ""
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(PastabilityTheme.studioPaper)
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
