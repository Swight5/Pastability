import PastabilityCore
import SwiftUI

struct SmartActionsView: View {
    let item: ClipItem
    @Bindable var controller: PastabilityController
    let onDismiss: () -> Void

    private var sourceText: String {
        if !item.textContent.isEmpty { return item.textContent }
        return item.ocrText ?? item.title
    }

    private var filteredActions: [SmartActionID] {
        let q = controller.smartActionFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return SmartActionID.allCases }
        return SmartActionID.allCases.filter {
            $0.title.lowercased().contains(q) || $0.category.lowercased().contains(q)
        }
    }

    private var transformedPreview: String {
        SmartPasteEngine.apply(controller.selectedSmartAction, to: sourceText)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(PastabilityTheme.craftOrange)
                Text("Smart Paste & Developer Transforms")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(.white)
                Spacer()
                Text("⌘K")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
                Button("Done", action: onDismiss)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.black)

            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)

            HStack(spacing: 0) {
                VStack(spacing: 8) {
                    TextField("Filter 27 actions (JWT, CSV, Base64, secret, PDF…)", text: $controller.smartActionFilterText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color(red: 20/255, green: 20/255, blue: 24/255), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 12)
                        .padding(.top, 10)

                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(filteredActions) { action in
                                Button {
                                    controller.selectedSmartAction = action
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: action.symbolName)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .frame(width: 18)
                                            .foregroundStyle(controller.selectedSmartAction == action ? .white : PastabilityTheme.cobaltLabel)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(action.title)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(.white)
                                            Text(action.category)
                                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                                .foregroundStyle(.white.opacity(controller.selectedSmartAction == action ? 0.8 : 0.45))
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(controller.selectedSmartAction == action ? PastabilityTheme.cobaltLabel : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 12)
                    }
                }
                .frame(width: 280)
                .background(Color.black)

                Rectangle().fill(Color.white.opacity(0.10)).frame(width: 1)

                VStack(alignment: .leading, spacing: 12) {
                    Text("LIVE OUTPUT · \(controller.selectedSmartAction.title.uppercased())")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))

                    ScrollView {
                        Text(transformedPreview)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.92))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .background(Color(red: 16/255, green: 16/255, blue: 20/255), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.10), lineWidth: 1))

                    HStack(spacing: 10) {
                        Button {
                            controller.pasteTransformedText(transformedPreview, saveAsNewClip: true, sourceTitle: item.title)
                            onDismiss()
                        } label: {
                            Label("Save & Paste", systemImage: "doc.badge.plus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            controller.pasteTransformedText(transformedPreview, saveAsNewClip: false)
                            onDismiss()
                        } label: {
                            Label("Paste Output ↩", systemImage: "arrow.turn.down.left")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(PastabilityTheme.cobaltLabel, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 10/255, green: 10/255, blue: 12/255))
            }
        }
        .frame(width: 680, height: 450)
        .preferredColorScheme(.dark)
        .onAppear {
            controller.smartActionFilterText = ""
            controller.selectedSmartAction = SmartPasteEngine.recommendedAction(for: item)
        }
    }
}
