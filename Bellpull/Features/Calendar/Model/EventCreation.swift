import Foundation

enum EventCreation: Equatable, Sendable {
    case created
    case noCalendar
    /// The calendar on screen stopped taking events; writing to another would surprise.
    case calendarUnavailable(title: String)
    case rejected(reason: String)

    var failureMessage: String? {
        switch self {
        case .created: nil
        case .noCalendar: String(localized: "No calendar on this Mac accepts new events.")
        case .calendarUnavailable(let title):
            String(localized: "“\(title)” no longer accepts new events. Choose another calendar.")
        case .rejected(let reason): reason
        }
    }
}
