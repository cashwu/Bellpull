import Foundation
import Testing

@testable import CalculatorEngine

/// E numbers refer to docs/superpowers/specs/2026-12-29-calculator-dates.md.
@Suite("Chinese dates")
struct ChineseDatesTests {
    private static let locale = "zh-Hant_TW@hours=h23"

    @Test(
        arguments: [
            // E2
            .display("15 march 2024 + 3 days", "2024年3月18日"),
            .badges("15 march 2024 + 3 days", source: "2024年3月15日 星期五", target: "星期一"),
            // E3
            .display("next monday", "7月27日"),
            .badges("next monday", source: "7月24日 星期五", target: "星期一"),
            .badges("days until christmas", source: "7月24日 星期五", target: "12月25日 星期五"),
            .display("date in tokyo", "7月24日 星期五"),
            // E4
            .display("weekday 15 march 2024", "星期五"),
            .badges("weekday 15 march 2024", source: "2024年3月15日", target: "Day of the Week"),
            // E5
            .display("oct 28 2027 9am-5pm et in cet", "2027年10月28日 星期四 15:00 – 23:00"),
            .expression("oct 28 2027 9am-5pm et in cet", "2027年10月28日 星期四 09:00 – 17:00"),
            // E6
            .display("week 11 2024", "2024年3月10日 週日 – 3月16日 週六"),
            // E7
            .display("week 1 2026", "2025年12月28日 週日 – 2026年1月3日 週六"),
            // E8
            .badges("days in february 2024", source: "2024年2月", target: "Total"),
            .badges("days left in the year", source: "2026", target: "Remaining"),
            // E9
            .display("now to iso", "2026-07-24T00:18:00+00:00")
        ] as [CalcCase])
    func datesReadYearMonthDayThenWeekday(_ row: CalcCase) throws {
        let row = row.offline.withLocale(Self.locale)
        #expect(try row.actual() == row.expected)
    }

    /// E1. The word between them comes from the interface language's table, which a test host does not pick.
    @Test(arguments: [
        ("unix 1710513000", "2024年3月15日", "14:30"),
        ("tomorrow at 9am", "7月25日", "09:00"),
        ("oct 28 at 1pm et in tokyo", "10月29日 星期四", "02:00")
    ])
    func aDateLeadsItsClock(_ query: String, _ day: String, _ clock: String) throws {
        let result = try #require(try CalcFixtures.evaluate(query, locale: Self.locale))
        guard case .value(let display, let copy) = result.payload else {
            Issue.record("\(query) has no value")
            return
        }
        #expect(display.hasPrefix(day + " "))
        #expect(display.hasSuffix(" " + clock))
        #expect(copy == display)
    }

    /// E1. Traditional Chinese joins a date and a clock with a space alone.
    @Test func theTraditionalChineseTableJoinsWithASpace() throws {
        let path = try #require(Bundle.module.path(forResource: "zh-Hant", ofType: "lproj"))
        let table = try #require(Bundle(path: path))
        #expect(table.localizedString(forKey: "%@ at %@", value: nil, table: nil) == "%1$@ %2$@")
    }

    /// E10. The language decides the order, not the region.
    @Test(
        arguments: [
            .display("15 march 2024 + 3 days", "18 March, 2024"),
            .badges("15 march 2024 + 3 days", source: "Friday, 15 March, 2024", target: "Monday"),
            .display("oct 28 2027 9am-5pm et in cet", "Thursday, 28 October, 2027, 15:00 – 23:00"),
            .expression("oct 28 2027 9am-5pm et in cet", "Thursday, 28 October, 2027, 09:00 – 17:00"),
            .badges("days left in the year", source: "2026", target: "Remaining"),
            .display("week 11 2024", "Sun, 10 Mar – Sat, 16 Mar, 2024"),
            .display("week 1 2026", "Sun, 28 Dec – Sat, 3 Jan, 2026"),
            .badges("days in february 2024", source: "February 2024", target: "Total")
        ] as [CalcCase])
    func englishInTaiwanKeepsItsOrder(_ row: CalcCase) throws {
        let row = row.offline.withLocale("en_TW@hours=h23")
        #expect(try row.actual() == row.expected)
    }
}
