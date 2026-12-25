import AppKit
import PastabilityCore
import SwiftUI

/// Everything in one clip, on paper.
struct ClipPaper: View {
    let item: ClipItem
    let controller: PastabilityController
    /// Slides the cobalt copy out behind the paper.
    var showsCopy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let concealed = controller.isConcealed(item)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let name = item.imageFileName, let image = controller.cachedImage(for: name) {
                    Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                if let color = item.parsedColor {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(color)).frame(height: 110)
                }
                ForEach(item.kind == .file ? item.filePaths : [], id: \.self) { path in
                    HStack(spacing: 9) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 24, height: 24)
                        Text(URL(fileURLWithPath: path).lastPathComponent).lineLimit(1).truncationMode(.middle)
                    }
                    .font(.system(size: 12.5))
                }
                text(concealed: concealed)
                if controller.qrPreviewClipID == item.id, let code = QRCodeGenerator.makeImage(from: item.textContent, size: 320) {
                    Image(nsImage: code).interpolation(.none).resizable().scaledToFit()
                        .frame(maxWidth: 200)
                        .padding(8)
                        .background(.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityLabel("QR code")
                }
            }
            .foregroundStyle(SlipTone.paper.text)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background { SlipBackground(tone: .paper, radius: 12, fold: 25, peel: item.isPinned ? 1 : 0, copyOffset: showsCopy ? 1 : 0) }
        .environment(\.slipTone, .paper)
        .environment(\.colorScheme, .light)
        .frame(maxHeight: .infinity)
        .animation(reduceMotion ? nil : Motion.peel, value: item.isPinned)
    }

    @ViewBuilder
    private func text(concealed: Bool) -> some View {
        let body = item.textContent.isEmpty ? (item.ocrText ?? "") : item.textContent
        if concealed {
            Text(SensitiveDataDetector.redact(body)).font(.system(size: 13, design: .default))
            Button("Reveal") { controller.toggleReveal(item) }.buttonStyle(.slip(size: .small))
        } else if item.kind == .code {
            Text(SlipTone.paper.highlighted(code: body, size: 12)).lineSpacing(2).textSelection(.enabled)
        } else if item.kind != .file, !body.isEmpty {
            Text(body).font(.system(size: 13, design: .default)).lineSpacing(3).textSelection(.enabled)
        }
    }
}

struct ClipFacts: View {
    let item: ClipItem
    @Environment(\.slipTone) private var tone

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 5) {
            fact("Copied", ClipDate.full(item.createdAt))
            if let app = item.sourceAppName { fact("From", app) }
            if let width = item.imageWidth, let height = item.imageHeight { fact("Size", "\(width) × \(height)") }
            if item.wordCount > 0, item.kind == .text { fact("Length", "\(item.wordCount) words, \(item.textContent.count) characters") }
            if item.pasteCount > 0 { fact("Used", item.pasteCount == 1 ? "Once" : "\(item.pasteCount) times") }
        }
        .font(.system(size: 12))
    }

    private func fact(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(tone.tertiary)
            Text(value).foregroundStyle(tone.secondary).lineLimit(1)
        }
    }
}
