import PastabilityCore
import SwiftUI

final class HoveredDay: ObservableObject {
    @Published var day: InsightsSummary.Day?
}

struct InsightsView: View {
    let controller: PastabilityController
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if controller.plan.hasPro {
            let summary = InsightsSummary(items: controller.items)
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    headline(summary)
                    DailyChart(days: summary.days)
                    HStack(alignment: .top, spacing: 36) {
                        mostReused(summary).frame(maxWidth: .infinity, alignment: .leading)
                        sources(summary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(28)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        } else {
            EmptyNote(doodle: .bulb, title: "Insights is part of Pro", message: ProFeature.insights.detail) {
                Button("See What’s in Pro") { controller.showPlan(for: .insights) }.buttonStyle(.slip(.primary))
            }
        }
    }

    private func headline(_ summary: InsightsSummary) -> some View {
        let pastes = summary.pasteCount == 1 ? "once" : "\(summary.pasteCount.formatted()) times"
        return VStack(alignment: .leading, spacing: 6) {
            Text(summary.pasteCount == 0 ? "Nothing reused yet." : "You’ve reused clips \(pastes).")
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(tone.text)
            Text(summary.pasteCount == 0
                 ? "Paste or copy a saved clip and it will show up here."
                 : "\(summary.reusedClipCount) of your \(summary.clipCount.formatted()) saved clips were used again.")
                .font(.system(size: 14))
                .foregroundStyle(tone.secondary)
        }
    }

    private func mostReused(_ summary: InsightsSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Most reused")
            if summary.mostReused.isEmpty { Text("None yet").font(.system(size: 13)).foregroundStyle(tone.tertiary) }
            ForEach(summary.mostReused) { clip in
                Button {
                    withAnimation(reduceMotion ? nil : Motion.glide) {
                        controller.resetFilters()
                        controller.studioSection = .clips
                        controller.select(clip)
                    }
                } label: {
                    HStack(spacing: 9) {
                        SourceIcon(item: clip, controller: controller, size: 16)
                        Text(clip.displayTitle(concealed: controller.isConcealed(clip))).foregroundStyle(tone.text).lineLimit(1)
                        Spacer(minLength: 8)
                        Text("\(clip.pasteCount)").monospacedDigit().foregroundStyle(tone.secondary)
                    }
                    .font(.system(size: 13))
                    .frame(height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DipButtonStyle(depth: 0.98))
                .help("Show This Clip")
            }
        }
    }

    private func sources(_ summary: InsightsSummary) -> some View {
        let largest = max(summary.topSources.first?.count ?? 1, 1)
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Where clips come from")
            if summary.topSources.isEmpty { Text("None yet").font(.system(size: 13)).foregroundStyle(tone.tertiary) }
            ForEach(summary.topSources) { source in
                HStack(spacing: 10) {
                    Text(source.name).foregroundStyle(tone.text).lineLimit(1).frame(width: 104, alignment: .leading)
                    GeometryReader { geometry in
                        UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                            .fill(Brand.orange)
                            .frame(width: max(3, geometry.size.width * CGFloat(source.count) / CGFloat(largest)), height: 10)
                            .frame(maxHeight: .infinity)
                    }
                    Text("\(source.count)").monospacedDigit().foregroundStyle(tone.secondary).frame(minWidth: 24, alignment: .trailing)
                }
                .font(.system(size: 13))
                .frame(height: 24)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(tone.secondary).accessibilityAddTraits(.isHeader)
    }
}

/// Clips saved per day. Point at a day to read its number.
private struct DailyChart: View {
    let days: [InsightsSummary.Day]
    @StateObject private var hovered = HoveredDay()
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let peak = max(days.map(\.count).max() ?? 0, 1)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Clips saved each day").font(.system(size: 13, weight: .semibold)).foregroundStyle(tone.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(caption(peak: peak)).font(.system(size: 12)).monospacedDigit().foregroundStyle(tone.tertiary)
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(days) { day in
                    let isHovered = hovered.day == day
                    VStack(spacing: 7) {
                        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                            .fill(isHovered ? Brand.paper : Brand.orange)
                            .frame(maxWidth: 24)
                            .frame(height: day.count == 0 ? 0 : max(3, 120 * CGFloat(day.count) / CGFloat(peak)))
                            .frame(height: 120, alignment: .bottom)
                            .frame(maxWidth: .infinity)
                            .overlay(alignment: .bottom) { Hairline() }
                        Text(axisLabel(day))
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(isHovered ? tone.text : tone.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside { hovered.day = day } else if hovered.day == day { hovered.day = nil }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(day.date.formatted(.dateTime.month(.wide).day()))
                    .accessibilityValue("\(day.count) clips")
                }
            }
            .animation(reduceMotion ? nil : Motion.snap, value: hovered.day)
        }
    }

    private func caption(peak: Int) -> String {
        if let day = hovered.day {
            return "\(day.date.formatted(.dateTime.month(.abbreviated).day())): \(day.count == 1 ? "1 clip" : "\(day.count) clips")"
        }
        return "Last \(days.count) days. Most in a day: \(peak)"
    }

    /// Names the month on the first day shown and wherever a new month starts.
    private func axisLabel(_ day: InsightsSummary.Day) -> String {
        let startsMonth = day == days.first || Calendar.current.component(.day, from: day.date) == 1
        return day.date.formatted(startsMonth ? .dateTime.month(.abbreviated).day() : .dateTime.day())
    }
}
