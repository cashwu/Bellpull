import Foundation
import Testing

@testable import CalculatorEngine

/// E numbers refer to docs/superpowers/specs/2026-12-29-calculator-dates.md.
@Suite("Chinese date input")
struct ChineseDateInputTests {
    private static let chinese = "zh-Hant_TW@hours=h23"

    @Test(
        arguments: [
            // E11
            .display("2024年3月15日 + 3 days", "2024年3月18日"),
            .badges("2024年3月15日 + 3 days", source: "2024年3月15日 星期五", target: "星期一"),
            .display("2024 年 03 月 05 日", "2024年3月5日"),
            .display("3月15日 + 3 days", "3月18日"),
            .display("2024年3月18日 - 2024年3月15日", "3 days"),
            // E12
            .display("今天", "7月24日"),
            .display("明天 + 3 days", "7月28日"),
            .display("昨天", "7月23日"),
            // E13
            .display("days until 12月25日", "154 days"),
            .display("weekday 2024年3月15日", "星期五"),
            .display("3月1日 to 3月31日", "30 days"),
            .badges("(明天 - 昨天) * 2", source: "Expression", target: "Days"),
            .display("what is 3月15日 + 3 days?", "3月18日"),
            .display("今天 9am-5pm et in cet", "7月23日 星期四 15:00 – 23:00"),
            .display("10月28日 9am-5pm et in cet", "10月28日 星期三 14:00 – 22:00"),
            .display("10月28日 10:00-17:00 et in cet", "10月28日 星期三 15:00 – 22:00"),
            .display("3月15日 - 3", "3月12日")
        ] as [CalcCase])
    func readsAChineseDate(_ row: CalcCase) throws {
        let row = row.offline.withLocale(Self.chinese)
        #expect(try row.actual() == row.expected)
    }

    /// E14. The answer follows the interface language, while what was typed stays as typed.
    @Test(
        arguments: [
            .display("2024年3月15日 + 3 days", "18 March, 2024"),
            .display("今天", "24 July"),
            .expression("今天", "今天"),
            .expression("2024年3月15日 + 3 days", "2024年3月15日 + 3 days"),
            .expression("2024 年 3 月 15 日 + 3 days", "2024 年 3 月 15 日 + 3 days"),
            .expression("Week Number of 3月15日", "week number of 3月15日"),
            .expression("what is 3月15日 + 3 days", "3月15日 + 3 days"),
            .expression("(明天 - 昨天) * 2", "(明天 - 昨天) × 2"),
            .expression("25 march - 3月5日", "25 march - 3月5日"),
            .expression("2024年3月15日 - 3月15日", "2024年3月15日 - 3月15日"),
            .expression("tomorrow - 明天", "tomorrow - 明天")
        ] as [CalcCase])
    func anEnglishInterfaceReadsItToo(_ row: CalcCase) throws {
        #expect(try row.offline.actual() == row.expected)
    }

    /// E15
    @Test(arguments: [
        "2024年2月30日", "2024年13月1日", "2024年0月1日", "13月5日", "103月5日", "2024年3月15日1", "113年3月15日", "113年 3月15日", "24年3月15日 + 3 days",
        "2024年3月", "3月15日 09", "3月15日, 2024", "3月15日 09:00",
        "3月15日 09 + 3 days", "(今天 - 3月15日 09) * 2", "3月15日 09-", "3月15日-3", "10月29日 星期四 02:00 + 3 hours",
        "今天天氣", "今天 天氣", "打開今天的筆記", "星期五 + 3 days"
    ])
    func staysSilentOnOtherChineseText(_ query: String) throws {
        for locale in [Self.chinese, "en_US"] {
            let row = CalcCase.noResult(query).offline.withLocale(locale)
            #expect(try row.actual() == row.expected)
        }
    }

    /// E11 and E16. A copied answer is a date the calculator reads back.
    @Test(arguments: [
        ("15 march 2024", "zh-Hant_TW@hours=h23"), ("tomorrow", "zh-Hant_TW@hours=h23"),
        ("15 march 2024", "en_US"), ("3 january 2027 at 9am", "en_US"),
        ("3 january 2027 at 9am", "en_TW@hours=h23")
    ])
    func aCopiedAnswerReadsBack(_ query: String, _ locale: String) throws {
        let first = try #require(try CalcFixtures.evaluate(query, locale: locale))
        guard case .value(_, let copy) = first.payload else {
            Issue.record("\(query) has no value")
            return
        }
        let second = try #require(try CalcFixtures.evaluate(copy, locale: locale))
        #expect(second.payload == first.payload)
    }

    /// E16
    @Test(
        arguments: [
            .display("18 March, 2024 + 3 days", "21 March, 2024"),
            .display("March 15, 2024 + 3 days", "18 March, 2024"),
            .display("march 15th,2024", "15 March, 2024"),
            .display("15th of march, 2024", "15 March, 2024"),
            .display("15 March, 2024 at 2:30 PM + 3 hours", "15 March, 2024 at 5:30 PM"),
            .display("days until 15 march, 2027", "234 days"),
            .display("18 March, 2024 - March 15, 2024", "3 days"),
            .expression("18 March, 2024 + 3 days", "18 March 2024 + 3 days"),
            // A comma that is not before a year keeps its own meaning.
            .display("max(3, 2024)", "2,024"),
            .display("average of 3, 2024", "1,013.5")
        ] as [CalcCase])
    func aCommaBeforeTheYearIsRead(_ row: CalcCase) throws {
        #expect(try row.offline.actual() == row.expected)
    }

    /// E16. The comma is dropped before a decimal comma can claim it.
    @Test(
        arguments: [
            .display("March 15,2024 + 3 days", "18 March, 2024"),
            .expression("18 March, 2024 + 3 days", "18 March 2024 + 3 days"),
            .expression("2024年3月15日 + 3 days", "2024年3月15日 + 3 days")
        ] as [CalcCase])
    func aDecimalCommaRegionReadsTheSameDates(_ row: CalcCase) throws {
        let row = row.offline.localized(.italian)
        #expect(try row.actual() == row.expected)
    }
}
