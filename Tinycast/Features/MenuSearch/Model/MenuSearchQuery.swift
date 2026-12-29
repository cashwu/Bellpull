import Foundation

enum MenuSearchQuery {
    static let resultLimit = 200
    /// Up to this many characters, a learned query outranks the title it spells out.
    private static let shortQuery = 3

    static func rank(
        _ items: [MenuSearchItem], for query: String, usage: MenuItemUsage = .none
    ) -> [MenuSearchItem] {
        let whole = FuzzyMatch.Query(query)
        guard !whole.isEmpty else { return [] }
        let terms = query.split(whereSeparator: \Character.isWhitespace).map(String.init)
            .map(FuzzyMatch.Query.init)
        let typed = LauncherRankingStore.normalize(query)
        // Counted as typed: the normalized form spells a two-character Chinese title in seven.
        let isLong = query.trimmingCharacters(in: .whitespacesAndNewlines).count > shortQuery
        return items.compactMap { item -> Candidate? in
            let quality = SearchRelevance.quality(whole, fields: item.searchFields())
            let termScore = terms.compactMap { FuzzyMatch.score($0, candidate: item.title) }
                .reduce(0, +)
            guard quality != nil || termScore > 0 else { return nil }
            return Candidate(
                item: item, quality: quality, termScore: termScore, usage: usage.usage(for: item),
                typed: typed, isLong: isLong)
        }
        .sorted { $0.precedes($1) }
        .prefix(resultLimit)
        .map(\.item)
    }

    private struct Candidate {
        let item: MenuSearchItem
        let quality: Int?
        let termScore: Int
        let frecency: Double
        let isFullTitle: Bool
        /// 2 when picked by this very text before, 1 when by text it begins, else 0.
        let learned: Int
        /// The kind of match alone, without how much of the title it covered.
        let kind: Int

        init(
            item: MenuSearchItem, quality: Int?, termScore: Int, usage: LauncherUsage, typed: String,
            isLong: Bool
        ) {
            self.item = item
            self.quality = quality
            self.termScore = termScore
            frecency = usage.frecency
            // Cells sit further apart than a shape can reach, so dividing it out leaves the cell.
            kind = quality.map { $0 / (SearchRelevance.shapeSpan + 1) } ?? -1
            isFullTitle =
                isLong
                && quality.map { $0 >= SearchRelevance.cell(.name, .exact) ?? .max } == true
            learned =
                usage.searchTerms.contains(typed)
                ? 2 : usage.searchTerms.contains { $0.hasPrefix(typed) } ? 1 : 0
        }

        func precedes(_ other: Candidate) -> Bool {
            if isFullTitle != other.isFullTitle { return isFullTitle }
            if learned != other.learned { return learned > other.learned }
            if learned > 0, frecency != other.frecency { return frecency > other.frecency }
            if kind != other.kind { return kind > other.kind }
            if frecency != other.frecency { return frecency > other.frecency }
            if let quality, let otherQuality = other.quality, quality != otherQuality {
                return quality > otherQuality
            }
            if termScore != other.termScore { return termScore > other.termScore }
            if item.displayPath != other.item.displayPath {
                return item.displayPath.localizedCaseInsensitiveCompare(other.item.displayPath)
                    == .orderedAscending
            }
            return item.title.localizedCaseInsensitiveCompare(other.item.title) == .orderedAscending
        }
    }
}
