import Foundation

/// Dates the grammars do not read, respelled as ones they do: `2024年3月15日` and `明天`, and the
/// comma an English answer writes before its year (`18 March, 2024`).
struct CalcDateInput {
    /// The whole query, with every such date in the grammars' own spelling.
    let query: String
    private let respellings: [Respelling]

    private struct Respelling {
        let typed: String
        let canonical: String
        /// Earlier occurrences of `canonical` in `query`, which the user may have typed themselves.
        let precedingMatches: Int
    }

    /// nil when `typed` holds no such date, which is almost every query.
    init?(_ typed: String) {
        let text = Self.withoutYearCommas(typed)
        var query = ""
        var respellings: [Respelling] = []
        var cursor = text.startIndex
        for (range, canonical) in Self.chineseDates(in: text) {
            query += text[cursor..<range.lowerBound]
            respellings.append(
                Respelling(
                    typed: String(text[range]), canonical: canonical,
                    precedingMatches: query.ranges(of: canonical).count))
            query += canonical
            cursor = range.upperBound
        }
        query += text[cursor...]
        guard query != typed else { return nil }
        self.query = query
        self.respellings = respellings
    }

    /// An echoed expression with the Chinese dates back as typed. The comma stays out: a region with a
    /// decimal comma would show it as `;`.
    func echo(_ expression: String) -> String {
        // Last first, so a restored date never shifts the count of one before it.
        respellings.reversed().reduce(into: expression) { text, respelling in
            let matches = text.ranges(of: respelling.canonical)
            guard matches.indices.contains(respelling.precedingMatches) else { return }
            text.replaceSubrange(matches[respelling.precedingMatches], with: respelling.typed)
        }
    }

    // MARK: - Chinese dates

    private static let relativeDays = ["今天": "today", "明天": "tomorrow", "昨天": "yesterday"]

    /// Each month's full name, the longest of its spellings.
    private static let monthNames = Dictionary(
        CalcDateTime.monthByName.map { ($0.value, $0.key) },
        uniquingKeysWith: { $0.count > $1.count ? $0 : $1 })

    /// Whole words only, so `今天天氣` is a search. The year takes four digits: `113年` is a Minguo year.
    /// A lone number after a date without a year is a half-typed clock, not the year English reads there.
    private static let chinesePattern = try? NSRegularExpression(
        pattern: #"""
            (?<![\p{L}\p{N}])
            (?: (今天|明天|昨天)
              | ([1-9]\d{3}) \s* 年 \s* (\d{1,2}) \s* 月 \s* (\d{1,2}) \s* 日
              | (\d{1,2}) \s* 月 \s* (\d{1,2}) \s* 日 (?! [\s,]* -? \d+ (?![\p{L}\p{N}:]) ) )
            (?![\p{L}\p{N}])
            """#, options: .allowCommentsAndWhitespace)

    private static func chineseDates(in text: String) -> [(range: Range<String.Index>, canonical: String)] {
        // Every date above holds 天 or 日, whose first UTF-8 bytes no English query carries.
        guard text.utf8.contains(where: { $0 == 0xE5 || $0 == 0xE6 }), let chinesePattern else { return [] }
        let matches = chinesePattern.matches(in: text, range: NSRange(text.startIndex..., in: text))
        return matches.compactMap { match in
            func group(_ index: Int) -> String? {
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
            guard let range = Range(match.range, in: text) else { return nil }
            if let word = group(1) { return relativeDays[word].map { (range, $0) } }
            guard let month = (group(3) ?? group(5)).flatMap({ Int($0) }), let name = monthNames[month],
                let day = (group(4) ?? group(6)).flatMap({ Int($0) })
            else { return nil }
            let year = group(2).map { " " + $0 } ?? ""
            return (range, "\(day) \(name)\(year)")
        }
    }

    // MARK: - The comma before a year

    private static let yearCommaPattern: NSRegularExpression? = {
        let month = CalcDateTime.monthByName.keys.sorted { $0.count > $1.count }.joined(separator: "|")
        let day = #"\d{1,2}(?:st|nd|rd|th)?"#
        return try? NSRegularExpression(
            pattern: #"(?<![\p{L}\p{N}])((?:\#(month))\s*\#(day)|\#(day)\s*(?:of\s+)?(?:\#(month)))"#
                + #"\s*,\s*(?=\d{4}(?![\p{L}\p{N}.,]))"#,
            options: .caseInsensitive)
    }()

    private static func withoutYearCommas(_ text: String) -> String {
        guard text.utf8.contains(0x2C), let yearCommaPattern else { return text }
        return yearCommaPattern.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1 ")
    }
}
