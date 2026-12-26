import Foundation

/// A folded menu query reused for every row title in one menu rebuild.
struct ActionMenuSearchQuery {
    private let needle: FuzzyMatch.Query?
    private let english: EnglishInterfaceText?

    var isEmpty: Bool { needle == nil }

    init(_ text: String, english: @autoclosure () -> EnglishInterfaceText = .current) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        needle = trimmed.isEmpty ? nil : FuzzyMatch.Query(trimmed)
        // The first read builds the tables, so opening a menu without typing does not pay for it.
        self.english = trimmed.isEmpty ? nil : english()
    }

    /// The better of the shown title's score and those of its English originals.
    func score(_ candidate: String) -> Int? {
        guard let needle else { return 0 }
        let titles = [candidate] + (english?.titles(for: candidate) ?? [])
        return titles.compactMap { FuzzyMatch.score(needle, candidate: $0) }.max()
    }
}
