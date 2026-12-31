import Foundation

/// Turns the shortcuts kept in System Settings › Keyboard › Text Replacements into snippets.
enum TextReplacementImport {
    /// The global preference macOS keeps them in; reading it needs no permission.
    static let preferenceKey = "NSUserDictionaryReplacementItems"

    private static let maximumNameLength = 40

    static func parse(_ value: Any?) -> [Snippet] {
        guard let entries = value as? [Any] else { return [] }
        return entries.compactMap { entry in
            guard let entry = entry as? [String: Any],
                (entry["on"] as? NSNumber)?.boolValue != false,
                let keyword = (entry["replace"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines), !keyword.isEmpty,
                let text = entry["with"] as? String, !text.isEmpty
            else { return nil }
            return Snippet(name: name(for: text) ?? keyword, text: text, keyword: keyword)
        }
    }

    /// macOS gives them no name, so the first line with anything on it stands in.
    private static func name(for text: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline)
            .lazy.map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
        guard let line, line.count > maximumNameLength else { return line }
        return line.prefix(maximumNameLength) + "…"
    }
}

extension [Snippet] {
    /// Those whose keyword no other snippet has, even a disabled one; the first of each when they share one.
    func withUnusedKeywords(besides existing: [Snippet]) -> [Snippet] {
        var used = Set(existing.compactMap(\.listenedKeyword))
        return filter { snippet in
            guard let keyword = snippet.listenedKeyword else { return true }
            return used.insert(keyword).inserted
        }
    }
}

extension Snippet {
    /// The keyword as the listener compares it, so two that would both answer count as one.
    fileprivate var listenedKeyword: String? {
        guard let keyword else { return nil }
        let value = SnippetKeywordPolicy.Keyword(snippetID: "", value: keyword).value
        return value.isEmpty ? nil : value
    }
}
