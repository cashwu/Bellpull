import Foundation

/// The grammars write their patterns in English order; a Chinese date runs year, month, day, weekday.
enum CalcDateOrder {
    static func isChinese(_ calendar: Calendar) -> Bool {
        calendar.locale?.language.languageCode == .chinese
    }

    /// `EEEE, d MMMM, yyyy` as `y年M月d日 EEEE`; one without a spelled month (ISO, a lone year) stays.
    /// Year, month, day and weekday are all it carries over, so a clock comes from its own template.
    static func pattern(_ english: String, calendar: Calendar) -> String {
        guard isChinese(calendar), english.contains("MMM") else { return english }
        var pattern = english.contains("y") ? "y年M月" : "M月"
        if english.contains("d") { pattern += "d日" }
        let weekday = english.filter { $0 == "E" }
        return weekday.isEmpty ? pattern : pattern + " " + weekday
    }

    /// What stands between a day and a span of hours.
    static func spanSeparator(_ calendar: Calendar) -> String {
        isChinese(calendar) ? " " : ", "
    }

    /// The year stands at the end of an English span and at the start of a Chinese one.
    static func weekPatterns(
        from start: Date, to end: Date, calendar: Calendar
    ) -> (start: String, end: String) {
        let (short, full) = ("EEE, d MMM", "EEE, d MMM, yyyy")
        guard isChinese(calendar) else { return (short, full) }
        return (full, calendar.isDate(start, equalTo: end, toGranularity: .year) ? short : full)
    }
}
