import Foundation

/// One calendar on this Mac, as the Create Event form offers it.
struct EventCalendar: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    /// Two accounts can share a name, so the name alone cannot tell them apart.
    let accountID: String
    let accountName: String
    var color: MeetingEvent.CalendarColor?
    /// False for a subscription or Birthdays, which take no new events.
    var isWritable = true
}

/// Every writable calendar grouped by account, and the one macOS puts new events in.
struct EventCalendars: Equatable, Sendable {
    let writable: [EventCalendar]
    let systemDefaultID: String?

    init(_ calendars: [EventCalendar] = [], systemDefaultID: String? = nil) {
        writable = calendars.filter(\.isWritable).sorted {
            let account = $0.accountName.localizedStandardCompare($1.accountName)
            guard account == .orderedSame else { return account == .orderedAscending }
            guard $0.accountID == $1.accountID else { return $0.accountID < $1.accountID }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        self.systemDefaultID = systemDefaultID
    }

    func choice(selected: String?, remembered: String?) -> EventCalendar? {
        for id in [selected, remembered, systemDefaultID] {
            if let calendar = writable.first(where: { $0.id == id }) { return calendar }
        }
        return writable.first
    }
}
