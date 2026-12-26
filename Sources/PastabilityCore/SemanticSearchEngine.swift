import Foundation
import NaturalLanguage

public struct SearchMatch: Sendable {
    public let item: ClipItem
    public let score: Double
    public let matchedSemantically: Bool
    public let highlightedTerms: [String]

    public init(item: ClipItem, score: Double = 1, matchedSemantically: Bool = false, highlightedTerms: [String] = []) {
        self.item = item
        self.score = score
        self.matchedSemantically = matchedSemantically
        self.highlightedTerms = highlightedTerms
    }
}

public struct ParsedSearchQuery: Sendable {
    public let freeText: String
    public let appFilter: String?
    public let tagFilter: String?
    public let kindFilter: ClipKind?
    public let pinnedFilter: Bool?
}

public enum SemanticSearchEngine {
    private static let conceptGroups: [[String]] = [
        ["flight", "boarding", "airline", "airport", "itinerary", "gate", "seat", "pnr", "confirmation", "booking", "departure"],
        ["invoice", "receipt", "billing", "payment", "subtotal", "tax", "total", "usd", "stripe", "order", "amount"],
        ["password", "passcode", "wifi", "wi-fi", "secret", "token", "apikey", "key", "login", "credential", "ssid"],
        ["address", "street", "avenue", "suite", "zipcode", "postal", "shipping", "delivery", "location", "city"],
        ["meeting", "calendar", "zoom", "meet", "agenda", "notes", "call", "invite", "schedule", "standup"],
        ["color", "palette", "hex", "rgb", "hsl", "oklch", "swatch", "brand", "theme", "accent"],
        ["code", "function", "snippet", "swift", "python", "json", "sql", "script", "terminal", "command", "api", "bug", "error"],
        ["phone", "mobile", "contact", "email", "number", "reach", "cell"],
        ["link", "url", "website", "article", "bookmark", "http", "https", "page", "docs"]
    ]

    public static func parseQuery(_ raw: String) -> ParsedSearchQuery {
        var freeParts: [String] = []
        var appFilter: String?
        var tagFilter: String?
        var kindFilter: ClipKind?
        var pinnedFilter: Bool?

        for piece in raw.split(whereSeparator: \.isWhitespace) {
            let token = String(piece)
            let lower = token.lowercased()
            if lower.hasPrefix("app:"), token.count > 4 {
                appFilter = String(lower.dropFirst(4))
            } else if lower.hasPrefix("tag:"), token.count > 4 {
                tagFilter = String(lower.dropFirst(4))
            } else if lower.hasPrefix("type:"), token.count > 5 {
                let rawKind = String(lower.dropFirst(5))
                kindFilter = ClipKind.allCases.first { $0.rawValue == rawKind || $0.displayName.lowercased() == rawKind }
            } else if lower == "is:pinned" || lower == "pinned:true" {
                pinnedFilter = true
            } else {
                freeParts.append(token)
            }
        }

        return ParsedSearchQuery(
            freeText: freeParts.joined(separator: " "),
            appFilter: appFilter,
            tagFilter: tagFilter,
            kindFilter: kindFilter,
            pinnedFilter: pinnedFilter
        )
    }

    public static func search(
        query: String,
        in items: [ClipItem],
        filterKind: ClipKind? = nil,
        pinnedOnly: Bool = false,
        dateRange: DateRangeFilter = .allTime,
        tagFilter: String? = nil,
        sourceAppFilter: String? = nil,
        workspaceID: UUID? = nil,
        sortOrder: ClipSortOrder = .newest
    ) -> [SearchMatch] {
        let parsed = parseQuery(query)
        let effectivePinned = pinnedOnly || (parsed.pinnedFilter == true)
        let effectiveTag = (tagFilter ?? parsed.tagFilter)?.lowercased()
        let effectiveApp = (sourceAppFilter ?? parsed.appFilter)?.lowercased()
        let now = Date()

        let filtered = items.filter { item in
            if let workspaceID, item.workspaceID != workspaceID { return false }
            if effectivePinned && !item.isPinned { return false }
            if let filterKind {
                if item.kind.gallery != filterKind.gallery { return false }
            } else if let kind = parsed.kindFilter, item.kind != kind {
                return false
            }
            if !dateRange.includes(item.createdAt, relativeTo: now) { return false }
            if let effectiveTag, !effectiveTag.isEmpty {
                if !item.tags.contains(where: { $0.lowercased().contains(effectiveTag) }) { return false }
            }
            if let effectiveApp, !effectiveApp.isEmpty {
                let app = (item.sourceAppName ?? "").lowercased()
                if !app.contains(effectiveApp) { return false }
            }
            return true
        }

        let trimmed = parsed.freeText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return sortItems(filtered, by: sortOrder)
                .map { SearchMatch(item: $0, score: 1.0, matchedSemantically: false, highlightedTerms: []) }
        }

        let queryLower = trimmed.lowercased()
        let queryTokens = tokenize(queryLower)
        let expandedTokens = expandConcepts(for: queryTokens)
        let sentenceEmbedding = NLEmbedding.sentenceEmbedding(for: .english)
        let wordEmbedding = NLEmbedding.wordEmbedding(for: .english)

        var matches: [SearchMatch] = []
        matches.reserveCapacity(filtered.count)

        for item in filtered {
            let corpus = item.searchableCorpus.lowercased()
            let titleLower = item.title.lowercased()
            var lexicalScore = 0.0
            var semanticScore = 0.0
            var hitTerms: [String] = []

            if titleLower == queryLower {
                lexicalScore += 120
                hitTerms.append(queryLower)
            } else if titleLower.contains(queryLower) {
                lexicalScore += 80
                hitTerms.append(queryLower)
            } else if corpus.contains(queryLower) {
                lexicalScore += 55
                hitTerms.append(queryLower)
            }

            let corpusWords = Set(tokenize(corpus))
            var tokenHits = 0
            for qTok in queryTokens {
                if corpusWords.contains(qTok) {
                    lexicalScore += 24
                    tokenHits += 1
                    hitTerms.append(qTok)
                } else if let pref = corpusWords.first(where: { $0.hasPrefix(qTok) }) {
                    lexicalScore += 18
                    tokenHits += 1
                    hitTerms.append(pref)
                } else if qTok.count >= 4 {
                    let maxDist = qTok.count >= 7 ? 2 : 1
                    if let fuzzy = corpusWords.first(where: { abs($0.count - qTok.count) <= maxDist && levenshtein(qTok, $0, maxDistance: maxDist) <= maxDist }) {
                        lexicalScore += 14
                        tokenHits += 1
                        hitTerms.append(fuzzy)
                    }
                }
            }
            if !queryTokens.isEmpty && tokenHits == queryTokens.count {
                lexicalScore += 20
            }

            let conceptHits = expandedTokens.intersection(corpusWords)
            if !conceptHits.isEmpty {
                semanticScore += Double(min(conceptHits.count, 4)) * 18.0
                hitTerms.append(contentsOf: conceptHits.prefix(3))
            }

            if lexicalScore < 30 {
                let summaryCandidate = String((item.title + " " + item.previewLine).prefix(220)).lowercased()
                if let emb = sentenceEmbedding {
                    let dist = emb.distance(between: queryLower, and: summaryCandidate)
                    if dist.isFinite && dist < 0.92 {
                        semanticScore += max(0, (0.92 - dist) * 65.0)
                    }
                }
                if let wEmb = wordEmbedding, semanticScore < 20 {
                    for qTok in queryTokens.prefix(3) where qTok.count >= 3 {
                        for cWord in corpusWords.prefix(24) where cWord.count >= 3 {
                            let d = wEmb.distance(between: qTok, and: cWord)
                            if d.isFinite && d < 0.72 {
                                semanticScore += (0.72 - d) * 40.0
                                hitTerms.append(cWord)
                                break
                            }
                        }
                    }
                }
            }

            let total = lexicalScore + semanticScore
            if total >= 12.0 {
                let isSemantic = lexicalScore < 12.0 && semanticScore >= 12.0
                let recencyTieBreak = max(0, 5.0 - Date().timeIntervalSince(item.lastUsedAt) / 86_400.0)
                let pinBonus = item.isPinned ? 6.0 : 0.0
                let uniqueTerms = Array(NSOrderedSet(array: hitTerms)).compactMap { $0 as? String }
                matches.append(SearchMatch(item: item, score: total + recencyTieBreak + pinBonus, matchedSemantically: isSemantic, highlightedTerms: uniqueTerms))
            }
        }

        return matches.sorted { $0.score > $1.score }
    }

    private static func sortItems(_ items: [ClipItem], by order: ClipSortOrder) -> [ClipItem] {
        items.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            switch order {
            case .newest:
                return lhs.createdAt > rhs.createdAt
            case .recentlyUsed:
                return lhs.lastUsedAt > rhs.lastUsedAt
            case .mostUsed:
                if lhs.pasteCount != rhs.pasteCount { return lhs.pasteCount > rhs.pasteCount }
                return lhs.lastUsedAt > rhs.lastUsedAt
            case .oldest:
                return lhs.createdAt < rhs.createdAt
            }
        }
    }

    public static func tokenize(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 }
    }

    private static func expandConcepts(for queryTokens: [String]) -> Set<String> {
        var expanded: Set<String> = []
        let qSet = Set(queryTokens)
        for group in conceptGroups {
            let groupSet = Set(group)
            if !groupSet.isDisjoint(with: qSet) {
                expanded.formUnion(groupSet)
            }
        }
        expanded.subtract(qSet)
        return expanded
    }

    public static func levenshtein(_ lhs: String, _ rhs: String, maxDistance: Int = 2) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        if abs(a.count - b.count) > maxDistance { return maxDistance + 1 }
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }

        var prev = Array(0...b.count)
        var curr = Array(repeating: 0, count: b.count + 1)

        for i in 1...a.count {
            curr[0] = i
            var rowMin = curr[0]
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
                if curr[j] < rowMin { rowMin = curr[j] }
            }
            if rowMin > maxDistance { return maxDistance + 1 }
            swap(&prev, &curr)
        }
        return prev[b.count]
    }
}
