import CalculatorEngine
import Foundation
import Testing

@testable import Tinycast

/// E numbers refer to docs/superpowers/specs/2026-12-30-calculator-unix-dbm.md.
@MainActor
@Suite("Calculator Unix spans and dBm answers")
struct CalculatorConversionAnswerTests {
    private let now = Date(timeIntervalSince1970: 1_784_852_280)

    /// E1, E4, E8, E9 and E11: the card, its history entry and the copied text agree. History keeps the
    /// canonical answer, so each surface writes it in the region's format.
    @Test(arguments: [
        ("from 1700000000 to 1700003600", ".", "1 hr"),
        ("from 1700000000000 to 1700000061250", ".", "1 min 1.25 s"),
        ("from 1700000000000 to 1700000001250", ",", "1,25 s"),
        ("30 dBm in watts", ".", "1 W"),
        ("100 mW to dBm", ".", "20 dBm")
    ])
    func anAnswerIsShownKeptAndCopiedAlike(
        _ query: String, _ decimalSeparator: String, _ expected: String
    ) throws {
        let directory = try ScratchDirectory()
        let history = CalculatorHistoryStore(fileURL: directory.url.appending(path: "history.json"))

        let format = try format(decimalSeparator: decimalSeparator)
        let answer = try #require(evaluate(query, format: format))
        let entry = try #require(history.record(answer))

        #expect(format.localized(answer).payload == .value(display: expected, copyText: expected))
        #expect(entry.expression == query)
        #expect(format.localized(entry.result) == expected)
        #expect(format.localized(entry.copyText) == expected)
    }

    /// E3: a span up to now follows the clock instead of the first answer.
    @Test func aSpanToNowFollowsTheClock() throws {
        let query = "from 1700000000 to now"
        let first = try #require(evaluate(query, at: Date(timeIntervalSince1970: 1_700_000_060)))
        let second = try #require(evaluate(query, at: Date(timeIntervalSince1970: 1_700_000_120)))

        #expect(first.payload == .value(display: "1 min", copyText: "1 min"))
        #expect(second.payload == .value(display: "2 min", copyText: "2 min"))
    }

    /// E6 and E10: text without two stamps, or without a power on one side, stays a launcher search.
    @Test(arguments: ["from 20 to 30", "0912345678 to 0987654321", "30 dBm", "10 + 20 dBm to W"])
    func otherTextHasNoCard(_ query: String) {
        #expect(evaluate(query) == nil)
    }

    private func format(decimalSeparator: String) throws -> CalcNumberFormat {
        try #require(
            CalcNumberFormat(
                decimalSeparator: decimalSeparator, groupingSeparator: decimalSeparator == "," ? "." : ","))
    }

    private func evaluate(
        _ query: String, format: CalcNumberFormat = .english, at date: Date? = nil
    ) -> CalcResult? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: "en_US")
        return CalcMemo.evaluate(
            query, rates: .init(), format: format, now: date ?? now, calendar: calendar)
    }
}
