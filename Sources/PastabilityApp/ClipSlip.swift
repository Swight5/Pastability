import AppKit
import PastabilityCore
import SwiftUI

extension ClipItem {
    /// A name safe to show anywhere, including places that can't offer "Reveal".
    func displayTitle(concealed: Bool) -> String {
        concealed ? "Hidden secret" : title
    }

    var fileURLs: [URL] { filePaths.map { URL(fileURLWithPath: $0) } }
}

/// One clip. The active slip, the one Return pastes, is lit as paper. Pinned slips have a folded corner.
struct ClipSlip: View {
    let match: SearchMatch
    @Bindable var controller: PastabilityController
    let isActive: Bool
    /// A fixed height keeps grid rows aligned; `nil` lets the slip fit its content.
    var height: CGFloat?
    let onTransform: () -> Void
    let onEdit: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let radius: CGFloat = 14
    private let fold: CGFloat = 25

    private var item: ClipItem { match.item }
    private var tone: SlipTone { isActive ? .paper : .ink }
    private var isSelected: Bool { controller.selectedIDs.contains(item.id) }
    private var isCopied: Bool { controller.recentlyCopiedID == item.id }

    var body: some View {
        let concealed = controller.isConcealed(item)
        let peel: CGFloat = item.isPinned ? 1 : 0

        VStack(alignment: .leading, spacing: 9) {
            header
            ClipContent(match: match, controller: controller, concealed: concealed, isActive: isActive)
                .frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity, alignment: .topLeading)
                .clipped()
            if isActive {
                SlipActions(
                    item: item, controller: controller, isCopied: isCopied,
                    onTransform: onTransform, onEdit: onEdit
                )
                .transition(.opacity)
            }
        }
        .padding(12)
        .frame(height: height, alignment: .top)
        .environment(\.slipTone, tone)
        .background {
            SlipBackground(
                tone: tone, fill: hover.isOn ? tone.surfaceHover : tone.surface,
                radius: radius, fold: fold, peel: peel, copyOffset: isActive ? 1 : 0
            )
        }
        .overlay {
            SlipShape(radius: radius, fold: fold, peel: peel)
                .stroke(isSelected ? Brand.orange : .clear, lineWidth: 2.5)
        }
        .overlay(alignment: .topTrailing) { cornerButton }
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : Motion.peel, value: item.isPinned)
        .animation(reduceMotion ? nil : Motion.glide, value: isActive)
        .animation(reduceMotion ? nil : Motion.snap, value: hover.isOn)
        .onHover { hover.isOn = $0 }
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            if !controller.isSelectionMode { controller.pasteItem(item) }
        })
        .onTapGesture {
            if controller.isSelectionMode || NSEvent.modifierFlags.contains(.command) {
                withAnimation(reduceMotion ? nil : Motion.snap) { controller.toggleSelection(for: item.id) }
            } else {
                withAnimation(reduceMotion ? nil : Motion.glide) { controller.select(item) }
            }
        }
        .contextMenu {
            ClipMenu(item: item, controller: controller, onTransform: onTransform, onEdit: onEdit)
        }
        .onDrag { item.dragProvider(store: controller.store) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.kind.displayName), \(item.displayTitle(concealed: concealed))")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var header: some View {
        HStack(spacing: 6) {
            if controller.isSelectionMode || isSelected {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(isSelected ? tone.link : tone.tertiary)
                    .contentTransition(.symbolEffect(.replace))
                    .transition(.scale.combined(with: .opacity))
            }
            SourceIcon(item: item, controller: controller, size: 15)
            Text(item.sourceAppName ?? item.kind.displayName)
                .foregroundStyle(tone.secondary)
                .lineLimit(1)
            Text(ClipDate.short(item.createdAt))
                .foregroundStyle(tone.tertiary)
                .fixedSize()
                .help(ClipDate.full(item.createdAt))

            Spacer(minLength: 0)

            if let position = controller.pasteQueue.firstIndex(of: item.id) {
                Label("\(position + 1)", systemImage: "list.number")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(tone.secondary)
                    .fixedSize()
                    .help("Number \(position + 1) in the paste queue")
            }
            if !isActive && hover.isOn && !controller.isSelectionMode {
                HStack(spacing: 2) {
                    SlipIconButton(symbol: isCopied ? "checkmark" : "square.on.square", label: "Copy", size: 24) {
                        controller.copyBackItem(item)
                    }
                    SlipIconButton(symbol: "arrow.turn.down.left", label: "Paste", size: 24) { controller.pasteItem(item) }
                }
                .transition(.opacity)
            }
        }
        .font(.system(size: 11.5, weight: .semibold))
        .frame(height: 18)
        .padding(.trailing, 18)
    }

    /// The corner is the pin: fold it to keep a clip at the top.
    private var cornerButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.glide) { controller.togglePin(item) }
        } label: {
            Image(systemName: "pin")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(tone.tertiary)
                .opacity(!item.isPinned && (hover.isOn || isActive) ? 1 : 0)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle(depth: 0.8))
        .help(item.isPinned ? "Unpin" : "Pin")
        .accessibilityLabel(item.isPinned ? "Unpin" : "Pin")
    }
}

struct SourceIcon: View {
    let item: ClipItem
    let controller: PastabilityController
    let size: CGFloat
    @Environment(\.slipTone) private var tone

    var body: some View {
        Group {
            if let icon = controller.appIcon(for: item.sourceBundleID) {
                Image(nsImage: icon).resizable()
            } else if Theme.shared.look.icons == .stickers {
                DoodleView(doodle: item.kind.doodle, size: size * 1.15, edge: !tone.isPaper)
            } else {
                Image(systemName: item.kind.symbolName)
                    .font(.system(size: size * 0.75, weight: .medium))
                    .foregroundStyle(tone.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Actions

/// Paste, Copy, Transform and everything else for the active clip.
struct SlipActions: View {
    let item: ClipItem
    let controller: PastabilityController
    let isCopied: Bool
    let onTransform: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button { controller.pasteItem(item) } label: {
                Label("Paste", systemImage: "arrow.turn.down.left")
            }
            .buttonStyle(.slip(.primary))
            .help("Paste into the last app (Return)")

            CopyButton(isCopied: isCopied) { controller.copyBackItem(item) }

            Spacer(minLength: 0)

            SlipIconButton(symbol: "wand.and.stars", label: "Transform", shortcut: "⌘K", action: onTransform)
            Menu {
                ClipMenu(item: item, controller: controller, onTransform: onTransform, onEdit: onEdit)
            } label: {
                SlipIcon(symbol: "ellipsis", isPainted: true)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
            .accessibilityLabel("More Actions")
        }
    }
}

struct ClipMenu: View {
    let item: ClipItem
    let controller: PastabilityController
    let onTransform: () -> Void
    let onEdit: () -> Void
    var onOpen: (() -> Void)?

    var body: some View {
        Button("Paste") { controller.pasteItem(item) }
        Button("Paste as Plain Text") { controller.pasteItem(item, plainTextOnly: true) }
        Button("Copy") { controller.copyBackItem(item) }
        if controller.isClipSensitive(item) {
            Button("Copy with Secrets Masked") {
                controller.copyOnlyString(SensitiveDataDetector.redact(item.textContent), label: "Copied with secrets masked")
            }
        }
        if let onOpen { Button("Open", action: onOpen) }
        Divider()
        Button("Transform…", action: onTransform)
        Button("Add to Paste Queue") { controller.enqueueItem(item.id) }
        if !item.textContent.isEmpty {
            Button("Show QR Code") {
                controller.select(item)
                controller.qrPreviewClipID = item.id
                onOpen?()
            }
        }
        kindActions
        Divider()
        Button(item.isPinned ? "Unpin" : "Pin") { controller.togglePin(item) }
        Menu("Move to Gallery") {
            Button("None") { controller.assignWorkspace(nil, to: [item.id]) }
            Divider()
            ForEach(controller.workspaces) { workspace in
                Toggle(workspace.name, isOn: Binding(
                    get: { item.workspaceID == workspace.id },
                    set: { controller.assignWorkspace($0 ? workspace.id : nil, to: [item.id]) }
                ))
            }
        }
        Button("Edit…", action: onEdit)
        if !item.textContent.isEmpty {
            Button("Save as Snippet") { controller.saveClipAsSnippet(item) }
        }
        Divider()
        Button("Delete", role: .destructive) { controller.deleteItem(item) }
    }

    @ViewBuilder
    private var kindActions: some View {
        if item.kind == .link, let url = URL(string: item.textContent) {
            Button("Open Link") { NSWorkspace.shared.open(url) }
        }
        if let text = item.ocrText, !text.isEmpty, item.imageFileName != nil {
            Button("Copy Text from Image") { controller.copyOnlyString(text, label: "Text from image copied") }
        }
        if let url = item.fileURLs.first {
            Button("Open File") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(item.fileURLs) }
            Button("AirDrop…") { controller.airDrop(item.fileURLs) }
            if item.kind == .file {
                Button("Make a ZIP on the Desktop") { controller.compressToZip(item.fileURLs) }
                Button("Copy Path") { controller.copyOnlyString(url.path, label: "Path copied") }
            }
        }
    }
}

// MARK: - Content

struct ClipContent: View {
    let match: SearchMatch
    let controller: PastabilityController
    let concealed: Bool
    let isActive: Bool

    @Environment(\.slipTone) private var tone
    private var item: ClipItem { match.item }
    private var text: String {
        // Long clips only ever show their first lines here.
        let source = String(item.textContent.prefix(isActive ? 1200 : 400))
        return concealed ? SensitiveDataDetector.redact(source) : source
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            preview
            if isActive || concealed { smartActions }
            tags
            if controller.qrPreviewClipID == item.id, isActive { qrCode }
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch item.kind {
        case .image, .screenshot:
            VStack(alignment: .leading, spacing: 7) {
                if let name = item.imageFileName, let image = controller.cachedImage(for: name) {
                    Color.clear
                        .frame(height: isActive ? 128 : 92)
                        .overlay(alignment: .top) { Image(nsImage: image).resizable().scaledToFill() }
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(tone.hairline))
                }
                titleText
            }
        case .color:
            if let color = item.parsedColor {
                HStack(spacing: 11) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(color))
                        .frame(width: 52, height: 38)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(tone.hairline))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(color.hexString).font(.system(size: 14, weight: .medium, design: .monospaced)).foregroundStyle(tone.text)
                        Text(color.rgbString).font(.system(size: 11, design: .monospaced)).foregroundStyle(tone.tertiary)
                    }
                    .lineLimit(1)
                }
            }
        case .code:
            Text(tone.highlighted(code: text, size: 11.5))
                .lineSpacing(2)
                .lineLimit(isActive ? 12 : 4)
        case .link:
            VStack(alignment: .leading, spacing: 3) {
                titleText
                Text(tone.marked(text, terms: match.highlightedTerms))
                    .font(.system(size: 11.5))
                    .foregroundStyle(tone.link)
                    .lineLimit(isActive ? 3 : 1)
                    .truncationMode(.middle)
            }
        case .file:
            HStack(spacing: 11) {
                if let url = item.fileURLs.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable()
                        .frame(width: 36, height: 36)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        titleText
                        Text(fileDetail(url)).font(.system(size: 11.5)).foregroundStyle(tone.tertiary).lineLimit(1).truncationMode(.middle)
                    }
                }
            }
        case .text:
            Text(tone.marked(text, terms: match.highlightedTerms))
                .font(.system(size: 13, weight: .medium, design: .default))
                .lineSpacing(2.5)
                .foregroundStyle(tone.text)
                .lineLimit(isActive ? 10 : 3)
        }
    }

    private var titleText: some View {
        Text(tone.marked(item.title, terms: match.highlightedTerms))
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(tone.text)
            .lineLimit(isActive ? 2 : 1)
    }

    private func fileDetail(_ url: URL) -> String {
        guard FileManager.default.fileExists(atPath: url.path) else { return "Moved or deleted" }
        let folder = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        return [controller.formattedFileSize(at: url.path), folder].compactMap { $0 }.joined(separator: " · ")
    }

    /// Shortcuts that only make sense for this particular content.
    @ViewBuilder
    private var smartActions: some View {
        let trimmed = item.textContent.trimmingCharacters(in: .whitespacesAndNewlines)
        if controller.isClipSensitive(item) {
            HStack(spacing: 6) {
                Button {
                    controller.toggleReveal(item)
                } label: {
                    Label(concealed ? "Reveal" : "Hide", systemImage: concealed ? "eye" : "eye.slash")
                }
                if SmartPasteEngine.isJWT(trimmed), isActive {
                    Button("Decode JWT") { controller.copyOnlyString(SmartPasteEngine.decodeJWT(trimmed), label: "Decoded token copied") }
                }
            }
            .buttonStyle(.slip(.secondary, size: .small))
        } else if let color = item.parsedColor {
            HStack(spacing: 6) {
                ForEach([("Hex", color.hexString), ("RGB", color.rgbString), ("HSL", color.hslString)], id: \.0) { name, value in
                    Button(name) { controller.copyOnlyString(value, label: "\(value) copied") }.help("Copy \(value)")
                }
            }
            .buttonStyle(.slip(.secondary, size: .small))
        } else if SmartPasteEngine.isUnixTimestamp(trimmed) {
            let readable = SmartPasteEngine.formatUnixTimestamp(trimmed)
            Button {
                controller.copyOnlyString(readable, label: "Date copied")
            } label: {
                Label(readable.components(separatedBy: "\n")[0].replacingOccurrences(of: "Local: ", with: ""), systemImage: "clock")
            }
            .buttonStyle(.slip(.secondary, size: .small))
            .help("Copy as a date")
        }
    }

    @ViewBuilder
    private var tags: some View {
        let workspace = controller.workspace(for: item.workspaceID)
        if workspace != nil || !item.tags.isEmpty {
            HStack(spacing: 8) {
                if let workspace {
                    HStack(spacing: 5) {
                        Circle().fill(Color.workspace(workspace.accentHex)).frame(width: 6, height: 6)
                        Text(workspace.name)
                    }
                }
                ForEach(item.tags.prefix(4), id: \.self) { Text("#\($0)") }
            }
            .font(.system(size: 11))
            .foregroundStyle(tone.tertiary)
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private var qrCode: some View {
        if let image = QRCodeGenerator.makeImage(from: item.textContent, size: 220) {
            HStack(spacing: 12) {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 104, height: 104)
                    .padding(6)
                    .background(.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityLabel("QR code")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Scan with your phone’s camera. Nothing leaves your Mac.")
                        .font(.system(size: 12))
                        .foregroundStyle(tone.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Hide Code") { controller.qrPreviewClipID = nil }.buttonStyle(.slip(size: .small))
                }
            }
        }
    }
}

// MARK: - Editing

/// Title, text and tags for the selected clip.
struct ClipEditor: View {
    let item: ClipItem
    @Bindable var controller: PastabilityController
    var textHeight: CGFloat?

    @Environment(\.slipTone) private var tone

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            TextField("Title", text: $controller.editTitleDraft).fieldBox()
            if !item.textContent.isEmpty {
                TextEditor(text: $controller.editBodyDraft)
                    .fieldBox()
                    .frame(height: textHeight)
                    .accessibilityLabel("Text")
            }
            TagEditor(item: item, controller: controller)
            HStack {
                Spacer()
                Button("Cancel") { controller.isEditingSelectedClip = false }.buttonStyle(.slip())
                Button("Save Changes") { controller.saveEdits(for: item.id) }.buttonStyle(.slip(.primary))
            }
        }
    }
}

struct TagEditor: View {
    let item: ClipItem
    @Bindable var controller: PastabilityController
    @Environment(\.slipTone) private var tone

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !item.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(item.tags, id: \.self) { tag in
                            Button {
                                controller.removeTag(tag, from: item.id)
                            } label: {
                                HStack(spacing: 5) {
                                    Text("#\(tag)")
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(tone.tertiary)
                                }
                            }
                            .buttonStyle(.slip(size: .small))
                            .help("Remove Tag")
                            .accessibilityLabel("Remove tag \(tag)")
                        }
                    }
                }
            }
            TextField("Add a tag", text: $controller.newTagDraft)
                .fieldBox()
                .onSubmit {
                    controller.addTag(controller.newTagDraft, to: [item.id])
                    controller.newTagDraft = ""
                }
        }
    }
}
