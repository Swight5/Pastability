import Foundation

/// Usage figures worked out from the clips currently in the vault. Nothing extra is recorded.
public struct InsightsSummary: Sendable {
    public struct Day: Identifiable, Sendable, Equatable {
        public let date: Date
        public let count: Int
        public var id: Date { date }
    }

    public struct Source: Identifiable, Sendable, Equatable {
        public let name: String
        public let count: Int
        public var id: String { name }
    }

    public let clipCount: Int
    public let pasteCount: Int
    public let reusedClipCount: Int
    public let days: [Day]
    public let topSources: [Source]
    public let mostReused: [ClipItem]

    public init(items: [ClipItem], dayCount: Int = 14, now: Date = Date(), calendar: Calendar = .current) {
        clipCount = items.count
        pasteCount = items.reduce(0) { $0 + $1.pasteCount }
        reusedClipCount = items.count { $0.pasteCount > 0 }

        let perDay = Dictionary(grouping: items) { calendar.startOfDay(for: $0.createdAt) }.mapValues(\.count)
        let today = calendar.startOfDay(for: now)
        days = (0..<dayCount).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map { Day(date: $0, count: perDay[$0] ?? 0) }
        }

        topSources = Dictionary(grouping: items.compactMap(\.sourceAppName)) { $0 }
            .map { Source(name: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }
            .prefix(5)
            .map { $0 }

        mostReused = Array(
            items.filter { $0.pasteCount > 0 }
                .sorted { ($0.pasteCount, $0.lastUsedAt) > ($1.pasteCount, $1.lastUsedAt) }
                .prefix(5)
        )
    }
}
