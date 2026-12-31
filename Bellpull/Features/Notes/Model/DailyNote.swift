import Foundation

/// The note a day is written in: an ordinary note, told apart only by its title.
enum DailyNote {
    static func title(on date: Date, in timeZone: TimeZone) -> String {
        // Fixed, so Macs set to another calendar or language still share one file for the day.
        date.formatted(
            Date.VerbatimFormatStyle(
                format: "\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits)",
                locale: Locale(identifier: "en_US_POSIX"), timeZone: timeZone,
                calendar: Calendar(identifier: .gregorian)))
    }
}
