import Foundation

/// What the Create Event prompt collects, before anything touches the calendar.
struct EventDraft: Sendable, Equatable {
    var title: String = ""
    var startOffsetMinutes: Int = 0
    var durationMinutes: Int = 30
    /// The start picked by date and time; nil measures `startOffsetMinutes` from the save.
    var chosenStart: Date?
    var allDay: EventDays?
    /// The calendar picked in this form; nil leaves the choice to `EventCalendars`.
    var calendarID: String?
    var location: String = ""
    var link: String = ""
    var notes: String = ""

    static let startOffsets = [0, 15, 30, 60]
    static let durations = [15, 30, 45, 60]

    /// Only the title is required; the rest has a default, or must make sense once filled in.
    var isValid: Bool { !trimmedTitle.isEmpty && !hasInvalidLink && allDay?.isValid != false }

    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    func start(from now: Date) -> Date {
        chosenStart ?? now.addingTimeInterval(TimeInterval(startOffsetMinutes * 60))
    }

    func end(from now: Date) -> Date {
        start(from: now).addingTimeInterval(TimeInterval(durationMinutes * 60))
    }

    static func label(startOffset minutes: Int, locale: Locale) -> String {
        minutes == 0 ? String(localized: "Now", locale: locale) : label(duration: minutes, locale: locale)
    }

    static func label(duration minutes: Int, locale: Locale) -> String {
        Duration.seconds(minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }

    var trimmedLocation: String? { Self.trimmed(location) }
    var trimmedNotes: String? { Self.trimmed(notes) }

    /// Read the way a quicklink is, minus the prose it accepts, such as "note: bring laptop".
    var url: URL? {
        switch QuicklinkDestination.detect(link) {
        case .web(let url):
            // `detect` rescues spaces by encoding them, which a host can never contain.
            if let host = url.host(percentEncoded: false), !host.isEmpty, !host.contains(" ") {
                url
            } else {
                nil
            }
        case .network(let url), .deeplink(let url):
            link.trimmingCharacters(in: .whitespacesAndNewlines).contains(where: \.isWhitespace)
                || url.absoluteString.hasSuffix("://") ? nil : url
        case .path, nil: nil
        }
    }

    var hasInvalidLink: Bool { Self.trimmed(link) != nil && url == nil }

    private static func trimmed(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    mutating func chooseOffset(_ minutes: Int) {
        startOffsetMinutes = minutes
        chosenStart = nil
    }

    /// Starts at the next whole hour; a date already picked stays.
    mutating func chooseDateAndTime(now: Date, calendar: Calendar) {
        guard chosenStart == nil else { return }
        chosenStart = calendar.dateInterval(of: .hour, for: now)?.end ?? now
    }

    /// The timed start stays underneath, for when all day is turned off again.
    mutating func setAllDay(_ isAllDay: Bool, now: Date, calendar: Calendar) {
        let day = calendar.startOfDay(for: start(from: now))
        allDay = isAllDay ? EventDays(first: day, last: day) : nil
    }
}
