import AppKit
import PastabilityCore
import SwiftUI

/// One clip in the shelf's gallery. Click copies, double-click pastes, and it drags into any app.
struct ShelfCard: View {
    static var size: CGSize { CGSize(width: Theme.shared.look.cardWidth, height: Theme.shared.look.cardHeight) }

    let match: SearchMatch
    let controller: PastabilityController
    let isActive: Bool
    /// The keys that paste this clip from anywhere, such as "⌃⌘1".
    let quickKeys: String?
    let onOpen: () -> Void
    let onTransform: () -> Void
    let onEdit: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: ClipItem { match.item }
    private var anim: Animation? { reduceMotion ? nil : Motion.glide }

    var body: some View {
        let isCopied = controller.recentlyCopiedID == item.id
        let isSelected = controller.selectedIDs.contains(item.id)
        let lifted = hover.isOn || isActive
        // Buttons only on the full-size card. On the small ones they would be too small to hit.
        let showsActions = hover.isOn && isActive && !controller.isSelectionMode
        let tone = ShelfCardFace.tone(for: item, isActive: isActive)

        ShelfCardFace(
            match: match, controller: controller, isActive: isActive, copyOffset: lifted ? 1 : 0,
            quickKeys: controller.isSelectionMode ? nil : quickKeys, showsFooterText: !showsActions
        )
        .overlay {
            CardInteraction(onClick: click, onDoubleClick: pasteClicked) { view, event in
                let selection = controller.shelfMatches.map(\.item).filter { controller.selectedIDs.contains($0.id) }
                let dragged = isSelected && selection.count > 1 ? selection : [item]
                ClipDragger.shared.begin(dragged, controller: controller, from: view, event: event)
            }
        }
        .overlay(alignment: .bottom) {
            if showsActions { hoverActions.environment(\.slipTone, tone)
                    // The footer's text leaves first, so the two never overlap.
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.14).delay(0.07)), removal: .opacity.animation(.linear(duration: 0.05))))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if controller.isSelectionMode {
                ZStack {
                    Circle().fill(isSelected ? Brand.orange : .clear)
                    Circle().stroke(isSelected ? Brand.ink : tone.secondary, lineWidth: 2)
                    if isSelected { Image(systemName: "checkmark").font(.system(size: 9, weight: .black)).foregroundStyle(Brand.onOrange) }
                }
                .frame(width: 18, height: 18)
                .padding(7)
                .allowsHitTesting(false)
            }
        }
        .overlay {
            if isCopied {
                CopiedBurst(seed: Theme.shared.look.bursts ? item.pasteCount &+ Int(item.id.uuid.0) : nil).transition(reduceMotion ? .opacity : .scale(scale: 0.2).combined(with: .opacity))
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .offset(x: lifted && !reduceMotion ? 2 : 0, y: lifted && !reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : Motion.peel, value: lifted)
        .animation(reduceMotion ? nil : Motion.peel, value: item.isPinned)
        .animation(reduceMotion ? nil : Motion.pop, value: isCopied)
        .animation(anim, value: controller.isSelectionMode)
        .onHover { hover.isOn = $0 }
        .contextMenu { ClipMenu(item: item, controller: controller, onTransform: onTransform, onEdit: onEdit, onOpen: onOpen) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { controller.copyBackItem(item) }
        .accessibilityAction(named: "Paste") { controller.pasteItem(item) }
        .accessibilityAction(named: "Open") { onOpen() }
    }

    private var accessibilityText: String {
        let concealed = controller.isConcealed(item)
        let place = controller.clipboardItemID == item.id ? ", on the clipboard" : ""
        return "\(item.kind.singularName), \(item.displayTitle(concealed: concealed))\(item.isPinned ? ", pinned" : "")\(place)"
    }

    private func click(_ modifiers: NSEvent.ModifierFlags) {
        if controller.isSelectionMode || modifiers.contains(.command) {
            withAnimation(anim) { controller.toggleSelection(for: item.id) }
        } else {
            withAnimation(anim) { controller.select(item) }
            controller.copyBackItem(item)
        }
    }

    /// The first click may have moved another card under the pointer, so this pastes the clip that click picked.
    private func pasteClicked() {
        guard !controller.isSelectionMode, let clicked = controller.shelfActive(in: controller.shelfMatches)?.item else { return }
        controller.pasteItem(clicked)
    }

    private var hoverActions: some View {
        HStack(spacing: 0) {
            SlipIconButton(symbol: "arrow.turn.down.left", label: "Paste", size: 26) { controller.pasteItem(item) }
            SlipIconButton(symbol: "wand.and.stars", label: "Transform", size: 26, action: onTransform)
            SlipIconButton(symbol: "arrow.up.left.and.arrow.down.right", label: "Open", size: 26, action: onOpen)
            Spacer(minLength: 0)
            SlipIconButton(symbol: item.isPinned ? "pin.slash" : "pin", label: item.isPinned ? "Unpin" : "Pin", size: 26) {
                withAnimation(anim) { controller.togglePin(item) }
            }
        }
        .padding(.horizontal, 5)
        .frame(height: 32)
    }
}

/// What a card looks like, without behavior. Also used as the picture under the pointer while dragging.
struct ShelfCardFace: View {
    let match: SearchMatch
    let controller: PastabilityController
    let isActive: Bool
    var copyOffset: CGFloat = 0
    var quickKeys: String?
    var showsFooterText = true
    /// Set on the top card of a stack: its footer names the gallery instead of the clip.
    var gallery: GalleryInfo?
    /// Set for made-up clips in previews. Real ones ask the clipboard.
    var isOnClipboard: Bool?

    private static var radius: CGFloat { Brand.corner }
    private var item: ClipItem { match.item }

    /// Color clips are their own color, so their text follows from it.
    static func tone(for item: ClipItem, isActive: Bool) -> SlipTone {
        if let color = item.parsedColor, color.alpha > 0.5 { return color.readableTone }
        return isActive ? .paper : .ink
    }

    private var tone: SlipTone { Self.tone(for: item, isActive: isActive) }
    /// On a colored card, grays can disappear. Ink or paper always reads.
    private var footnote: Color { fill == nil ? tone.secondary : tone.text.opacity(0.85) }
    private var fill: Color? { item.parsedColor.flatMap { $0.alpha > 0.5 ? Color($0) : nil } }

    var body: some View {
        let concealed = controller.isConcealed(item)
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) { content(concealed: concealed) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            if let gallery { stackFooter(gallery) } else { footer }
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
        .background {
            SlipBackground(tone: tone, fill: fill, radius: Self.radius, fold: 25, peel: item.isPinned ? 1 : 0, copyOffset: copyOffset)
        }
        .overlay {
            // Pictures reach the corner, so the fold has to sit above them.
            if item.isPinned, item.imageFileName != nil {
                SlipFlap(radius: Self.radius, fold: 25, peel: 1).fill(Brand.orange)
                SlipFlap(radius: Self.radius, fold: 25, peel: 1).stroke(Brand.ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        }
        .environment(\.slipTone, tone)
    }

    // MARK: Footer

    private var footer: some View {
        let isOnClipboard = isOnClipboard ?? (controller.clipboardItemID == item.id)
        return HStack(spacing: 6) {
            Group {
                if Theme.shared.look.showsDetails { SourceIcon(item: item, controller: controller, size: 16).environment(\.slipTone, tone) }
                if isOnClipboard {
                    ClipboardDash()
                    Text("On clipboard").foregroundStyle(tone.text)
                } else if Theme.shared.look.showsDetails {
                    Text(ClipDate.age(item.createdAt)).foregroundStyle(footnote).help(ClipDate.full(item.createdAt))
                }
                Spacer(minLength: 0)
                if let quickKeys, Theme.shared.look.showsNumbers, !isOnClipboard {
                    Text(quickKeys)
                        .font(.slip(10, weight: .semibold))
                        .foregroundStyle(fill == nil ? tone.tertiary : footnote)
                        .help("Paste this clip from anywhere")
                }
            }
            .opacity(showsFooterText ? 1 : 0)
            .animation(.linear(duration: 0.07).delay(showsFooterText ? 0.05 : 0), value: showsFooterText)
        }
        .font(.slip(11, weight: .semibold))
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .frame(maxWidth: .infinity)
        .background(footerFill)
    }

    private func stackFooter(_ gallery: GalleryInfo) -> some View {
        HStack(spacing: 7) {
            GalleryIcon(gallery: gallery, size: 20, isOn: tone.isPaper, color: tone.text)
            Text(gallery.title).font(.slip(13, weight: .heavy)).foregroundStyle(tone.text)
            Spacer(minLength: 4)
            Text("\(gallery.count)").font(.slip(12, weight: .bold)).monospacedDigit().foregroundStyle(footnote)
        }
        .lineLimit(1)
        .padding(.horizontal, 11)
        .frame(height: 32)
        .background(footerFill)
    }

    /// The foot of every card carries the ink of its kind, so a glance tells them apart.
    private var footerFill: some View {
        ZStack {
            if item.imageFileName != nil { tone.surface }
            if fill != nil {
                tone.isPaper ? Brand.ink.opacity(0.08) : Color.white.opacity(0.09)
            } else {
                (gallery?.ink ?? item.kind.ink).opacity(tone.isPaper ? 0.34 : 0.24)
            }
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(concealed: Bool) -> some View {
        if concealed {
            VStack(alignment: .leading, spacing: 7) {
                DoodleView(doodle: .lock, size: 30, edge: !tone.isPaper)
                Text("Hidden secret").font(.slip(13, weight: .bold)).foregroundStyle(tone.text)
                Text(SensitiveDataDetector.redact(String(item.textContent.prefix(90))))
                    .font(.slip(10.5, design: .monospaced)).foregroundStyle(tone.tertiary).lineLimit(3)
            }
            .padding(12)
        } else {
            switch item.kind {
            case .text: textContent
            case .code: codeContent
            case .link: linkContent
            case .color: colorContent
            case .image, .screenshot: imageContent
            case .file: fileContent
            }
        }
    }

    private var textContent: some View {
        Text(tone.marked(String(item.textContent.prefix(260)), terms: match.highlightedTerms))
            .font(.slip(13, weight: .medium, design: .default))
            .lineSpacing(2)
            .foregroundStyle(tone.text)
            .lineLimit(6)
            .padding(.init(top: 11, leading: 12, bottom: 0, trailing: item.isPinned ? 20 : 10))
    }

    private var codeContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Caption(text: (item.codeLanguage ?? "Code").uppercased())
            Text(tone.highlighted(code: String(item.textContent.prefix(400)), size: 10.5 * Theme.shared.look.textScale))
                .lineSpacing(1.5)
                .lineLimit(6)
                // Several lines keep their shape and run off the edge. A single long one wraps.
                .fixedSize(horizontal: item.textContent.contains("\n"), vertical: false)
        }
        .padding(.init(top: 11, leading: 12, bottom: 0, trailing: item.textContent.contains("\n") ? 0 : 10))
        .frame(width: ShelfCard.size.width, alignment: .leading)
        .mask(LinearGradient(stops: [.init(color: .black, location: item.textContent.contains("\n") ? 0.82 : 1), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
    }

    private var linkContent: some View {
        let url = URL(string: item.textContent.trimmingCharacters(in: .whitespacesAndNewlines))
        let host = (url?.host() ?? item.title).replacingOccurrences(of: "www.", with: "")
        return VStack(alignment: .leading, spacing: 5) {
            Text(String(host.prefix(1)).uppercased())
                .font(.slip(15, weight: .heavy))
                .foregroundStyle(Brand.onCobalt)
                .frame(width: 28, height: 28)
                .background(Brand.cobalt, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Brand.ink, lineWidth: 1.5))
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(host).font(.slip(13, weight: .bold)).foregroundStyle(tone.link).lineLimit(2)
            if let path = url?.path(), path.count > 1 {
                Text(path).font(.slip(11, weight: .medium)).foregroundStyle(tone.secondary).lineLimit(2).truncationMode(.middle)
            }
        }
        .padding(12)
    }

    @ViewBuilder
    private var colorContent: some View {
        if let color = item.parsedColor {
            VStack(alignment: .leading, spacing: 3) {
                Text(color.hexString).font(.slip(17, weight: .heavy)).foregroundStyle(tone.text)
                Text(color.rgbString).font(.slip(10.5, weight: .medium, design: .monospaced)).foregroundStyle(tone.text.opacity(0.86))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(12)
        }
    }

    @ViewBuilder
    private var imageContent: some View {
        if let name = item.imageFileName, let image = controller.cachedImage(for: name) {
            // From the top-left corner, where a screenshot usually says what it is.
            Color.clear.overlay(alignment: .topLeading) { Image(nsImage: image).resizable().scaledToFill() }.clipped()
        } else {
            Text(item.title).font(.slip(13, weight: .semibold)).foregroundStyle(tone.text).padding(12)
        }
    }

    @ViewBuilder
    private var fileContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: -22) {
                ForEach(Array(item.fileURLs.prefix(3).enumerated()), id: \.offset) { index, url in
                    FilePreview(url: url, side: 54).rotationEffect(.degrees(Double(index) * 4)).zIndex(Double(-index))
                }
            }
            Text(item.filePaths.count > 1 ? "\(item.filePaths.count) files" : item.title)
                .font(.slip(12.5, weight: .bold)).foregroundStyle(tone.text).lineLimit(2).truncationMode(.middle)
            if let path = item.filePaths.first {
                Text(FileManager.default.fileExists(atPath: path) ? (controller.formattedFileSize(at: path) ?? "") : "Moved or deleted")
                    .font(.slip(11, weight: .medium)).foregroundStyle(tone.tertiary)
            }
        }
        .padding(.init(top: 10, leading: 12, bottom: 0, trailing: 10))
    }
}

/// A comic caption box.
struct Caption: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.slip(9, weight: .heavy))
            .tracking(0.6)
            .foregroundStyle(Brand.onOrange)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(height: 16)
            .background(Brand.orange, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Brand.ink, lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// One snippet, in the same gallery form.
struct SnippetCard: View {
    let snippet: SnippetItem
    let controller: PastabilityController
    let isActive: Bool
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tone = isActive ? SlipTone.paper : .ink
        let lifted = hover.isOn || isActive
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(snippet.title).font(.slip(13, weight: .bold)).foregroundStyle(tone.text).lineLimit(1)
                Text(snippet.body)
                    .font(.slip(12, weight: .medium, design: .default)).lineSpacing(1.5)
                    .foregroundStyle(tone.secondary).lineLimit(5)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack(spacing: 0) {
                if hover.isOn, isActive {
                    SlipIconButton(symbol: "square.on.square", label: "Copy Snippet", size: 26) { controller.useSnippet(snippet, copyOnly: true) }
                    Spacer()
                    SlipIconButton(symbol: "trash", label: "Delete Snippet", isDanger: true, size: 26) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { controller.deleteSnippet(snippet) }
                    }
                } else {
                    Text(snippet.keyword.isEmpty ? snippet.category : snippet.keyword)
                        .font(.slip(11, weight: .semibold)).foregroundStyle(tone.tertiary).lineLimit(1).padding(.leading, 5)
                    Spacer()
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
            .background(tone.isPaper ? Brand.ink.opacity(0.07) : Brand.paper.opacity(0.05))
        }
        .frame(width: ShelfCard.size.width, height: ShelfCard.size.height)
        .clipShape(RoundedRectangle(cornerRadius: Brand.corner, style: .continuous))
        .background { SlipBackground(tone: tone, radius: Brand.corner, fold: 25, peel: 0, copyOffset: lifted ? 1 : 0) }
        .contentShape(Rectangle())
        .offset(x: lifted && !reduceMotion ? 2 : 0, y: lifted && !reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : Motion.peel, value: lifted)
        .onHover { hover.isOn = $0 }
        .onTapGesture {
            withAnimation(reduceMotion ? nil : Motion.glide) { controller.selectedSnippetID = snippet.id }
            controller.useSnippet(snippet)
        }
        .environment(\.slipTone, tone)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Snippet, \(snippet.title)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { controller.useSnippet(snippet) }
    }
}
