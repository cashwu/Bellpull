import Foundation

/// The span between two bare Unix stamps, ten digits for seconds and thirteen for milliseconds:
/// `from 1700000000 to 1700003600`, `minutes between 1700000000000 and now`.
enum CalcUnixSpan {
    private enum End {
        case now
        case seconds(Int64)
        case milliseconds(Int64)

        init?(_ word: Substring) {
            if word == "now" {
                self = .now
                return
            }
            // A leading zero is a phone number.
            guard word.utf8.allSatisfy({ (48...57).contains($0) }), word.utf8.first != 48,
                let value = Int64(word)
            else { return nil }
            switch word.utf8.count {
            case 10: self = .seconds(value)
            case 13: self = .milliseconds(value)
            default: return nil
            }
        }

        var isStamp: Bool {
            if case .now = self { return false }
            return true
        }

        var isMilliseconds: Bool {
            if case .milliseconds = self { return true }
            return false
        }

        /// The spelling `CalcDateTime` reads.
        var phrase: String {
            switch self {
            case .now: "now"
            case .seconds(let value): "unix \(value)"
            case .milliseconds(let value): "unix \(value) ms"
            }
        }

        func milliseconds(now: Date) -> Int64 {
            switch self {
            case .now: Int64((now.timeIntervalSince1970 * 1000).rounded())
            case .seconds(let value): value * 1000
            case .milliseconds(let value): value
            }
        }
    }

    static func evaluate(_ query: String, now: Date, calendar: Calendar) -> CalcResult? {
        // The shortest span, `now to 1700000000`; every keystroke of an app search passes here.
        guard query.utf8.count >= 17, query.utf8.contains(where: { (48...57).contains($0) }) else {
            return nil
        }
        let words = query.lowercased().split(whereSeparator: \.isBlank)
        guard let first = words.firstIndex(where: { End($0) != nil }), first + 2 < words.count,
            let start = End(words[first]), let end = End(words[first + 2]), start.isStamp || end.isStamp,
            ["to", "and"].contains(words[first + 1])
        else { return nil }
        let head = words[..<first]
        let tail = words[(first + 3)...]
        // `halfway between` two bare numbers is their mean. Any other wording is `CalcDateTime`'s to refuse.
        // A stray `ms` would be read as the second stamp's own unit.
        guard head.first != "halfway", head.first != "midpoint", tail.isEmpty || tail.first == "in"
        else { return nil }

        let respelled =
            head.map(String.init) + [start.phrase, String(words[first + 1]), end.phrase]
            + tail.map(String.init)
        guard
            let span = CalcDateTime.evaluate(
                respelled.joined(separator: " "), now: now, calendar: calendar)
        else { return nil }
        var payload = span.payload
        if head.count <= 1, tail.isEmpty, start.isMilliseconds || end.isMilliseconds {
            let text = timespan(milliseconds: end.milliseconds(now: now) - start.milliseconds(now: now))
            payload = .value(display: text, copyText: text)
        }
        return CalcResult(
            expression: query, sourceBadge: span.sourceBadge, targetBadge: span.targetBadge, payload: payload)
    }

    /// `CalcFormatter.timespan` with the seconds' fraction kept: `1 min 1.25 s`.
    private static func timespan(milliseconds: Int64) -> String {
        let magnitude = abs(milliseconds)
        guard magnitude % 1000 != 0 else { return CalcFormatter.timespan(Double(milliseconds) / 1000) }
        let minutes = magnitude / 60_000
        let seconds = CalcFormatter.display(Double(magnitude % 60_000) / 1000) + " s"
        let whole = minutes == 0 ? "" : CalcFormatter.timespan(Double(minutes * 60)) + " "
        return (milliseconds < 0 ? "-" : "") + whole + seconds
    }
}
