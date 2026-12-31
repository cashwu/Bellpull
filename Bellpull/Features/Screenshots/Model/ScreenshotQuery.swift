import Foundation

/// What was typed, split into the words an image has to hold. Matching is by folded substring.
nonisolated struct ScreenshotQuery: Equatable, Sendable {
    let text: String
    let words: [String]

    init(_ typed: String) {
        text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        words = text.split(whereSeparator: \.isWhitespace)
            .map { SearchNormalization.fold(String($0)) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
