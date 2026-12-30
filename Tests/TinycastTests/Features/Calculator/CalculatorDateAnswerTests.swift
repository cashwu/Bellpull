import CalculatorEngine
import Foundation
import Testing

@testable import Tinycast

/// E numbers refer to docs/superpowers/specs/2026-12-29-calculator-dates.md.
@MainActor
@Suite("Calculator date answers")
struct CalculatorDateAnswerTests {
    private let now = Date(timeIntervalSince1970: 1_783_729_080)

    /// The engine takes the word between a date and a clock from the language the app runs in.
    private var joint: String {
        Bundle.main.preferredLocalizations.first == "zh-Hant" ? " " : " at "
    }

    /// E1, E2, E6 and E10: the card, its history entry and the copied text are one string.
    @Test(arguments: [
        ("zh-Hant_TW@hours=h23", "unix 1710513000", "2024年3月15日|14:30"),
        ("zh-Hant_TW@hours=h23", "15 march 2024 + 3 days", "2024年3月18日"),
        ("zh-Hant_TW@hours=h23", "week 11 2024", "2024年3月10日 週日 – 3月16日 週六"),
        ("en_TW@hours=h23", "unix 1710513000", "15 March, 2024|14:30"),
        ("en_TW@hours=h23", "15 march 2024 + 3 days", "18 March, 2024"),
        ("en_TW@hours=h23", "week 11 2024", "Sun, 10 Mar – Sat, 16 Mar, 2024")
    ])
    func aDateIsShownKeptAndCopiedAlike(_ locale: String, _ query: String, _ expected: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: locale)
        let expected = expected.replacing("|", with: joint)
        let directory = try ScratchDirectory()
        let history = CalculatorHistoryStore(fileURL: directory.url.appending(path: "history.json"))

        let answer = try #require(
            CalcMemo.evaluate(query, rates: .init(), format: .english, now: now, calendar: calendar))
        let entry = try #require(history.record(answer))

        #expect(answer.payload == .value(display: expected, copyText: expected))
        #expect(entry.result == expected)
        #expect(entry.copyText == expected)
    }
    /// E11, E12, E14 and E16: a typed date reaches the card, and its history row keeps what was typed.
    @Test(arguments: [
        ("zh-Hant_TW@hours=h23", "2024年3月15日 + 3 days", "2024年3月15日 + 3 days", "2024年3月18日"),
        ("en_TW@hours=h23", "2024年3月15日 + 3 days", "2024年3月15日 + 3 days", "18 March, 2024"),
        ("zh-Hant_TW@hours=h23", "明天", "明天", "7月12日"),
        ("en_TW@hours=h23", "18 March, 2024 + 3 days", "18 March 2024 + 3 days", "21 March, 2024")
    ])
    func aDateReadsBackFromItsOwnSpelling(
        _ locale: String, _ query: String, _ expression: String, _ expected: String
    ) throws {
        let directory = try ScratchDirectory()
        let history = CalculatorHistoryStore(fileURL: directory.url.appending(path: "history.json"))

        let answer = try #require(evaluate(query, locale: locale))
        let entry = try #require(history.record(answer))

        #expect(entry.expression == expression)
        #expect(entry.copyText == expected)
        #expect(evaluate(entry.copyText, locale: locale)?.payload == answer.payload)
    }

    /// E15: text that only mentions a day stays a launcher search.
    @Test(arguments: ["今天天氣", "3月15日 09", "113年3月15日"])
    func otherChineseTextHasNoCard(_ query: String) {
        #expect(evaluate(query, locale: "zh-Hant_TW@hours=h23") == nil)
    }

    private func evaluate(_ query: String, locale: String) -> CalcResult? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: locale)
        return CalcMemo.evaluate(query, rates: .init(), format: .english, now: now, calendar: calendar)
    }
}
