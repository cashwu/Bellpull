import Foundation

/// The days an all-day event covers, the last one included.
struct EventDays: Sendable, Equatable {
    private(set) var first: Date
    var last: Date

    init(first: Date, last: Date) {
        self.first = first
        self.last = last
    }

    var isValid: Bool { first <= last }

    /// Keeps the number of days, so moving a trip does not also mean retyping its end.
    mutating func moveFirst(to day: Date, calendar: Calendar) {
        let next = calendar.startOfDay(for: day)
        // Days already in the wrong order have no length to keep, and this may be the correction.
        guard isValid else {
            first = next
            return
        }
        // Noon, because where daylight saving starts at midnight a day begins an hour late.
        let noon = last.addingTimeInterval(12 * 60 * 60)
        let length = calendar.dateComponents([.day], from: first, to: noon).day ?? 0
        first = next
        last = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: length, to: next) ?? next)
    }
}
