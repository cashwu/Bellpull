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
}
