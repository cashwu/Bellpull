import Foundation

/// The English a translated interface string came from, so a search finds it in either language.
struct EnglishInterfaceText: Sendable {
    /// Built once from the interface language's own table; empty when that is English.
    static let current: EnglishInterfaceText = {
        guard let language = Bundle.tinycast.preferredLocalizations.first, language != "en" else {
            return EnglishInterfaceText(localized: [:], english: [:])
        }
        return EnglishInterfaceText(localized: table(language), english: table("en"))
    }()

    /// The text around a translation's one argument.
    private struct Pattern {
        let prefix: String
        let suffix: String

        /// Nil unless the format's only argument is a single `%@`.
        init?(_ format: String) {
            // An escaped percent sign is text; held aside so any `%` left over is another argument.
            let parts = format.replacingOccurrences(of: "%%", with: "\0").components(separatedBy: "%@")
            guard parts.count == 2, !parts.contains(where: { $0.contains("%") }) else { return nil }
            prefix = parts[0].replacingOccurrences(of: "\0", with: "%")
            suffix = parts[1].replacingOccurrences(of: "\0", with: "%")
        }

        /// Fewer fixed letters, as in "%@後", would match titles that have nothing to do with it.
        var isDistinctive: Bool { (prefix + suffix).count(where: \.isLetter) >= 2 }

        func argument(in shown: String) -> String? {
            guard shown.hasPrefix(prefix), shown.hasSuffix(suffix),
                shown.count > prefix.count + suffix.count
            else { return nil }
            return String(shown.dropFirst(prefix.count).dropLast(suffix.count))
        }
    }

    private struct Template {
        let localized: Pattern
        let english: Pattern
    }

    private var exact: [String: [String]] = [:]
    // Grouped by the character a title must start or end with: a menu checks every row per
    // keystroke, and trying each template on each row takes about 60 ms for 300 rows.
    private var templatesByFirst: [Character: [Template]] = [:]
    private var templatesByLast: [Character: [Template]] = [:]

    /// `localized` and `english` are the compiled tables, key to text.
    init(localized: [String: String], english: [String: String]) {
        for (key, value) in localized {
            // A key with no entry in the English table is its own English text.
            let original = english[key] ?? key
            if exact[value]?.contains(original) != true { exact[value, default: []].append(original) }
            guard let shown = Pattern(value), shown.isDistinctive, let source = Pattern(original)
            else { continue }
            let template = Template(localized: shown, english: source)
            if let first = shown.prefix.first {
                templatesByFirst[first, default: []].append(template)
            } else if let last = shown.suffix.last {
                templatesByLast[last, default: []].append(template)
            }
        }
    }

    /// Every English original other than the text itself; empty when there is none.
    func titles(for shown: String) -> [String] {
        let originals = exact[shown] ?? filledTemplates(for: shown)
        return originals.filter { $0 != shown }
    }

    private func filledTemplates(for shown: String) -> [String] {
        guard let first = shown.first, let last = shown.last else { return [] }
        let candidates = (templatesByFirst[first] ?? []) + (templatesByLast[last] ?? [])
        return candidates.flatMap { template -> [String] in
            guard let argument = template.localized.argument(in: shown) else { return [] }
            return (exact[argument] ?? [argument]).map {
                template.english.prefix + $0 + template.english.suffix
            }
        }
    }

    private static func table(_ language: String) -> [String: String] {
        guard
            let url = Bundle.tinycast.url(
                forResource: "Localizable", withExtension: "strings", subdirectory: nil,
                localization: language),
            let data = try? Data(contentsOf: url),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
        else { return [:] }
        return plist as? [String: String] ?? [:]
    }
}
