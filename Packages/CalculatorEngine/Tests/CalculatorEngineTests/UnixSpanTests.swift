import Foundation
import Testing

@testable import CalculatorEngine

/// E numbers refer to docs/superpowers/specs/2026-12-30-calculator-unix-dbm.md.
@Suite("Unix time spans")
struct UnixSpanTests {
    private static let start = "Tuesday, 14 November, 2023 at 10:13:20 PM"
    private static let end = "Tuesday, 14 November, 2023 at 11:13:20 PM"

    @Test(
        arguments: [
            // E1
            .display("from 1700000000 to 1700003600", "1 hr"),
            .display("between 1700000000 and 1700003600", "1 hr"),
            .display("1700000000 to 1700003600", "1 hr"),
            .copy("1700000000 to 1700003600", "1 hr"),
            .badges("from 1700000000 to 1700003600", source: start, target: end),
            .badges("between 1700000000 and 1700003600", source: start, target: end),
            .badges("1700000000 to 1700003600", source: start, target: end),
            .expression("From 1700000000 to 1700003600", "From 1700000000 to 1700003600"),
            .expression("between 1700000000 and 1700003600", "between 1700000000 and 1700003600"),
            .expression("1700000000 to 1700003600", "1700000000 to 1700003600"),
            // E2
            .display("minutes from 1700000000 to 1700003600", "60 minutes"),
            .display("1700000000 to 1700003600 in minutes", "60 minutes"),
            // 27.8 hours across two midnights: days count calendar days, as between any two moments.
            .display("whole days between 1700000000 and 1700100000", "2 days"),
            .display("whole hours between 1700000000 and 1700100000", "27 hours"),
            .display("minutes from 1700000000000 to 1700003600000", "60 minutes"),
            // E3
            .display("from 1700000000 to now", "140 wk 2 day 2 hr 4 min 40 s"),
            .display("now to 1700000000", "-140 wk 2 day 2 hr 4 min 40 s")
        ] as [CalcCase])
    func readsTwoStampsAsASpan(_ row: CalcCase) throws {
        #expect(try row.offline.actual() == row.expected)
    }

    @Test(
        arguments: [
            // E4
            .display("from 1700000000000 to 1700000001250", "1.25 s"),
            .copy("from 1700000000000 to 1700000001250", "1.25 s"),
            .display("from 1700000000000 to 1700000061250", "1 min 1.25 s"),
            .display("1700000000 to 1700000000005", "0.005 s"),
            .display("1700000000005 to 1700000001", "0.995 s"),
            .display("from 1700000000000 to 1700000060005", "1 min 0.005 s"),
            .display("seconds from 1700000000000 to 1700000001234", "1.234 seconds"),
            .display("1700000000000 to 1700000000005 in seconds", "0.005 seconds"),
            // E5
            .display("from 1700003600 to 1700000000", "-1 hr"),
            .display("from 1700000001250 to 1700000000000", "-1.25 s"),
            .display("from 1700000061250 to 1700000000000", "-1 min 1.25 s"),
            .display("from 1700000000000 to 1700003600000", "1 hr"),
            .display("from 1700000000000 to 1700000000000", "0 s")
        ] as [CalcCase])
    func keepsMillisecondsAndDirection(_ row: CalcCase) throws {
        #expect(try row.offline.actual() == row.expected)
    }

    /// E11
    @Test(
        arguments: [
            .display("from 1700000000000 to 1700000001250", "1,25 s"),
            .display("1.700.000.000 to 1.700.003.600", "1 hr")
        ] as [CalcCase])
    func readsAndWritesTheRegionsSeparators(_ row: CalcCase) throws {
        let row = row.offline.localized(.italian)
        #expect(try row.actual() == row.expected)
    }

    @Test(
        arguments: [
            // E6
            .noResult("from 20 to 30"),
            .noResult("from 1700000000 to 30"),
            .noResult("0912345678 to 0987654321"),
            .noResult("from 1700000000 to today"),
            .noResult("percent change from 1700000000 to 1700003600"),
            .noResult("1700000000 and 1700003600"),
            .noResult("1700000000 through 1700003600"),
            .noResult("minutes 1700000000 to 1700003600"),
            .noResult("1700000000 to 1700003600 ms"),
            .noResult("from -170000000 to 1700003600"),
            .noResult("from 1700000000.5 to 1700003600"),
            .noResult("from 1,700,000,000 to 1,700,003,600"),
            // E7
            .display("1700003600 - 1700000000", "3,600"),
            .display("halfway between 1700000000 and 1700003600", "1,700,001,800"),
            .display("midpoint between 1700000000 and 1700003600", "1,700,001,800")
        ] as [CalcCase])
    func leavesOtherNumbersAlone(_ row: CalcCase) throws {
        #expect(try row.offline.actual() == row.expected)
    }

    /// An answer from `now` must not be cached, and a date-dependent one is not a chain operand.
    @Test func isACalendarAnswer() throws {
        let answer = try #require(try CalcFixtures.evaluate("from 1700000000 to now"))
        #expect(answer.usesCalendar)
        #expect(!answer.canChain)
    }
}
