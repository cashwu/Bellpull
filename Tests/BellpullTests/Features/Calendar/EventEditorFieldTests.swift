import EventKit
import Foundation
import Testing

@testable import Bellpull

/// Example numbers refer to docs/superpowers/specs/2026-12-29-event-editor-fields.md.
@MainActor
@Suite("Event editor fields")
struct EventEditorFieldTests {
    private static let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }()

    private static func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private static let now = at(2026, 12, 29, 10)

    private func draft(_ change: (inout EventDraft) -> Void = { _ in }) -> EventDraft {
        var draft = EventDraft()
        draft.title = "Review"
        change(&draft)
        return draft
    }

    /// A real EventKit event, never saved, so no calendar access is needed.
    private func event(_ draft: EventDraft, now: Date = now) -> EKEvent {
        let event = EKEvent(eventStore: EKEventStore())
        event.fill(from: draft, now: now)
        return event
    }

    // MARK: Start

    @Test("E1: a title alone still makes a half-hour event from the moment it is saved")
    func aTitleAloneIsEnough() {
        let event = event(draft())
        #expect(event.title == "Review")
        #expect(event.startDate == Self.now)
        #expect(event.endDate == Self.at(2026, 12, 29, 10, 30))
        #expect(!event.isAllDay)
        #expect(event.location == nil)
        #expect(event.url == nil)
        #expect(event.notes == nil)
    }

    @Test("E2: choosing a date starts at the next whole hour, then keeps what is typed")
    func aChosenDateIsWritten() {
        let editor = EventEditorSession()
        editor.draft = draft()
        editor.chooseDateAndTime(now: Self.at(2026, 12, 29, 23, 20), calendar: Self.calendar)
        #expect(editor.draft.chosenStart == Self.at(2026, 12, 30))
        #expect(editor.focusedField == .startDate)
        editor.draft.chosenStart = Self.at(2027, 1, 5, 14)
        editor.draft.durationMinutes = 45
        let event = event(editor.draft)
        #expect(event.startDate == Self.at(2027, 1, 5, 14))
        #expect(event.endDate == Self.at(2027, 1, 5, 14, 45))
    }

    @Test("E3: choosing a date again keeps it, and a quick choice drops it")
    func quickChoicesReplaceAChosenDate() {
        var draft = draft { $0.chosenStart = Self.at(2027, 1, 5, 14) }
        draft.chooseDateAndTime(now: Self.now, calendar: Self.calendar)
        #expect(draft.chosenStart == Self.at(2027, 1, 5, 14))
        draft.chooseOffset(15)
        #expect(draft.chosenStart == nil)
        #expect(event(draft, now: Self.at(2026, 12, 29, 11)).startDate == Self.at(2026, 12, 29, 11, 15))
    }

    // MARK: All day

    @Test("E4: all day covers the start's day, and turning it off brings the time back")
    func allDayStartsOnTheChosenDay() {
        var draft = draft { $0.chosenStart = Self.at(2027, 1, 5, 14) }
        draft.setAllDay(true, now: Self.now, calendar: Self.calendar)
        let day = event(draft)
        #expect(day.isAllDay)
        #expect(day.startDate == Self.at(2027, 1, 5))
        #expect(Self.calendar.isDate(day.endDate, inSameDayAs: Self.at(2027, 1, 5)))
        draft.setAllDay(false, now: Self.now, calendar: Self.calendar)
        #expect(!event(draft).isAllDay)
        #expect(event(draft).startDate == Self.at(2027, 1, 5, 14))
    }

    @Test("E4: without a chosen date, all day covers the day the quick choice lands on")
    func allDayFollowsTheOffset() {
        var draft = draft { $0.startOffsetMinutes = 60 }
        draft.setAllDay(true, now: Self.at(2026, 12, 29, 23, 30), calendar: Self.calendar)
        #expect(draft.allDay == EventDays(first: Self.at(2026, 12, 30), last: Self.at(2026, 12, 30)))
    }

    @Test("E5: the last day is included, and moving the first day keeps the length")
    func severalDaysMoveTogether() {
        var draft = draft {
            $0.allDay = EventDays(first: Self.at(2027, 1, 5), last: Self.at(2027, 1, 7))
        }
        let event = event(draft)
        #expect(event.startDate == Self.at(2027, 1, 5))
        #expect(Self.calendar.isDate(event.endDate, inSameDayAs: Self.at(2027, 1, 7)))
        draft.allDay?.moveFirst(to: Self.at(2027, 1, 10), calendar: Self.calendar)
        #expect(draft.allDay == EventDays(first: Self.at(2027, 1, 10), last: Self.at(2027, 1, 12)))
        #expect(draft.isValid)
    }

    @Test("E5: a day that daylight saving starts an hour late still counts whole")
    func daylightSavingKeepsTheLength() throws {
        var santiago = Calendar(identifier: .gregorian)
        santiago.timeZone = try #require(TimeZone(identifier: "America/Santiago"))
        func day(_ day: Int) throws -> Date {
            let noon = DateComponents(year: 2027, month: 9, day: day, hour: 12)
            return santiago.startOfDay(for: try #require(santiago.date(from: noon)))
        }
        var days = EventDays(first: try day(5), last: try day(7))
        days.moveFirst(to: try day(15), calendar: santiago)
        #expect(days == EventDays(first: try day(15), last: try day(17)))
        days.moveFirst(to: try day(5), calendar: santiago)
        #expect(days == EventDays(first: try day(5), last: try day(7)))
    }

    @Test("E6: a last day before the first cannot be created")
    func reversedDaysAreInvalid() {
        var draft = draft {
            $0.allDay = EventDays(first: Self.at(2027, 1, 5), last: Self.at(2027, 1, 4))
        }
        #expect(!draft.isValid)
        draft.allDay?.moveFirst(to: Self.at(2027, 1, 3), calendar: Self.calendar)
        #expect(draft.allDay == EventDays(first: Self.at(2027, 1, 3), last: Self.at(2027, 1, 4)))
        #expect(draft.isValid)
    }

    // MARK: Calendars

    private static let home = EventCalendar(id: "home", title: "Home", accountID: "1", accountName: "iCloud")
    private static let work = EventCalendar(id: "work", title: "Work", accountID: "2", accountName: "Google")
    private static let team = EventCalendar(id: "team", title: "Team", accountID: "2", accountName: "Google")

    @Test("E7: writable calendars group by account, then by name")
    func calendarsGroupByAccount() {
        let holidays = EventCalendar(
            id: "holidays", title: "Holidays", accountID: "2", accountName: "Google", isWritable: false)
        let calendars = EventCalendars([Self.home, Self.work, holidays, Self.team])
        #expect(calendars.writable.map(\.id) == ["team", "work", "home"])
    }

    @Test("E7: accounts sharing a name stay apart")
    func accountsSharingANameStayApart() {
        func calendar(_ title: String, _ account: String) -> EventCalendar {
            EventCalendar(
                id: account + title, title: title, accountID: account, accountName: "Exchange")
        }
        let calendars = EventCalendars([
            calendar("A", "x"), calendar("B", "y"), calendar("C", "x"), calendar("D", "y")
        ])
        #expect(calendars.writable.map(\.accountID) == ["x", "x", "y", "y"])
    }

    @Test("E8: the picked calendar wins, then the remembered one, the system's, and the first")
    func theChoiceFallsBackInOrder() {
        let all = EventCalendars([Self.home, Self.work, Self.team], systemDefaultID: "home")
        #expect(all.choice(selected: "team", remembered: "work") == Self.team)
        #expect(all.choice(selected: nil, remembered: "work") == Self.work)
        #expect(all.choice(selected: nil, remembered: "deleted") == Self.home)
        #expect(all.choice(selected: "deleted", remembered: "work") == Self.work)
        var readOnlyWork = Self.work
        readOnlyWork.isWritable = false
        let lockedWork = EventCalendars([Self.home, readOnlyWork, Self.team], systemDefaultID: "home")
        #expect(lockedWork.choice(selected: nil, remembered: "work") == Self.home)
        let lockedDefault = EventCalendars([Self.home, readOnlyWork, Self.team], systemDefaultID: "work")
        #expect(lockedDefault.choice(selected: nil, remembered: nil) == Self.team)
        #expect(EventCalendars().choice(selected: "work", remembered: "work") == nil)
    }

    private final class Writes {
        var targets: [String] = []
        var result = EventCreation.created
    }

    private func store(_ scratch: ScratchDefaults, _ writes: Writes) -> CalendarStore {
        let settings = AppSettings(defaults: scratch.defaults, domain: scratch.name)
        let store = CalendarStore(
            settings: settings, readsEvents: true, defaults: scratch.defaults,
            readAccess: { .granted }, read: { _, _ in },
            write: { _, _, calendar, _ in
                writes.targets.append(calendar.id)
                return writes.result
            })
        store.showEventCalendars(
            EventCalendars([Self.home, Self.work, Self.team], systemDefaultID: "home"))
        return store
    }

    @Test("E9: only a calendar picked for an event that was created is remembered")
    func onlyASuccessfulPickIsRemembered() throws {
        let scratch = try ScratchDefaults("event-calendar")
        let writes = Writes()
        let store = store(scratch, writes)
        #expect(store.createEvent(draft(), now: Self.now) == .created)
        store.showEventCalendars(
            EventCalendars([Self.home, Self.work, Self.team], systemDefaultID: "team"))
        #expect(store.eventCalendar(for: draft())?.id == "team", "an untouched field remembers nothing")

        writes.result = .rejected(reason: "Offline")
        #expect(store.createEvent(draft { $0.calendarID = "work" }, now: Self.now) == .rejected(reason: "Offline"))
        #expect(store.eventCalendar(for: draft())?.id == "team", "a failed event remembers nothing")

        writes.result = .created
        #expect(store.createEvent(draft { $0.calendarID = "work" }, now: Self.now) == .created)
        #expect(store.eventCalendar(for: draft())?.id == "work")
        #expect(self.store(scratch, writes).eventCalendar(for: draft())?.id == "work", "kept across launches")
        #expect(writes.targets == ["home", "work", "work"])
    }

    @Test("E10: with nowhere to write, nothing is written")
    func noCalendarWritesNothing() throws {
        let writes = Writes()
        let store = store(try ScratchDefaults("event-calendar"), writes)
        store.showEventCalendars(EventCalendars())
        #expect(store.createEvent(draft(), now: Self.now) == .noCalendar)
        #expect(writes.targets.isEmpty)
    }

    @Test("E10: a calendar gone since it was shown is reported by name, not replaced")
    func aVanishedCalendarIsNotReplaced() throws {
        let scratch = try ScratchDefaults("event-calendar")
        let settings = AppSettings(defaults: scratch.defaults, domain: scratch.name)
        // The real writer: no calendar on this Mac carries this id, so nothing can be saved.
        let store = CalendarStore(
            settings: settings, readsEvents: true, defaults: scratch.defaults,
            readAccess: { .granted }, read: { _, _ in })
        let gone = EventCalendar(id: "bellpull-missing-calendar", title: "Gone", accountID: "1", accountName: "iCloud")
        store.showEventCalendars(EventCalendars([gone], systemDefaultID: gone.id))
        #expect(
            store.createEvent(draft { $0.calendarID = gone.id }, now: Self.now)
                == .calendarUnavailable(title: "Gone"))
        #expect(scratch.defaults.string(forKey: "lastEventCalendar") == nil)
    }

    @Test("E10: only the calendar the form named is ever written to")
    func theTargetIsNeverSubstituted() {
        let store = EKEventStore()
        let other = EKCalendar(for: .event, eventStore: store)
        let named = EKCalendar(for: .event, eventStore: store)
        let target = EventCalendar(
            id: named.calendarIdentifier, title: "Work", accountID: "2", accountName: "Google")
        #expect(CalendarStore.calendar(for: target, among: [other, named]) === named)
        #expect(CalendarStore.calendar(for: target, among: [other]) == nil)
    }

    @Test("E10: each failure has its own message")
    func failuresExplainThemselves() throws {
        let none = try #require(EventCreation.noCalendar.failureMessage)
        let gone = try #require(EventCreation.calendarUnavailable(title: "Work").failureMessage)
        #expect(gone.contains("Work"))
        #expect(gone != none)
        #expect(EventCreation.rejected(reason: "Offline").failureMessage == "Offline")
        #expect(EventCreation.created.failureMessage == nil)
    }

    // MARK: Details

    @Test("E11: a location and notes lose their edges, not their line breaks")
    func locationAndNotesAreTrimmed() {
        let filled = event(
            draft {
                $0.location = " 會議室 A "
                $0.notes = "\n第一行\n第二行\n"
            })
        #expect(filled.location == "會議室 A")
        #expect(filled.notes == "第一行\n第二行")
        let blank = event(
            draft {
                $0.location = "  "
                $0.notes = " \n "
            })
        #expect(blank.location == nil)
        #expect(blank.notes == nil)
    }

    @Test(
        "E12: an address is written, with https added to a bare one",
        arguments: [
            ("zoom.us/j/123", "https://zoom.us/j/123"),
            (" https://例子.tw/路徑 ", "https://xn--fsqu00a.tw/%E8%B7%AF%E5%BE%91"),
            ("zoommtg://zoom.us/join?confno=1", "zoommtg://zoom.us/join?confno=1"), ("  ", nil)
        ] as [(String, String?)])
    func addressesAreWritten(_ link: String, _ written: String?) {
        let draft = draft { $0.link = link }
        #expect(draft.isValid)
        #expect(!draft.hasInvalidLink)
        #expect(event(draft).url?.absoluteString == written)
    }

    @Test("R9: a written web meeting link can be joined")
    func aWrittenMeetingLinkIsJoinable() {
        let url = event(draft { $0.link = "zoom.us/j/123" }).url
        #expect(MeetingLink.detect(fields: [url?.absoluteString])?.provider == .zoom)
    }

    @Test(
        "E13: text that is not an address stops the event",
        arguments: ["開會用", "/Users/a", "https://", "https://a b.com", "note: bring laptop", "ftp://a b", "zoommtg://"])
    func otherTextIsNotAnAddress(_ link: String) {
        let draft = draft { $0.link = link }
        #expect(draft.hasInvalidLink)
        #expect(!draft.isValid)
    }

    // MARK: Focus

    @Test("E14: focus never stays on a field that left the form")
    func focusFollowsTheFieldsOnScreen() {
        let editor = EventEditorSession()
        editor.chooseDateAndTime(now: Self.now, calendar: Self.calendar)
        editor.setAllDay(true, now: Self.now, calendar: Self.calendar)
        #expect(editor.focusedField == .allDay)
        editor.focusedField = .lastDay
        editor.setAllDay(false, now: Self.now, calendar: Self.calendar)
        #expect(editor.focusedField == .allDay)
        editor.focusedField = .startDate
        editor.chooseOffset(15)
        #expect(editor.focusedField == .start)
    }

    @Test("E14: Tab walks the fields on screen, both ways", arguments: ["quick", "date", "allDay"])
    func tabSkipsHiddenFields(_ kind: String) {
        let editor = EventEditorSession()
        let timing: [EventEditorSession.Field]
        switch kind {
        case "date":
            editor.draft.chosenStart = Self.now
            timing = [.start, .startDate, .duration]
        case "allDay":
            editor.draft.allDay = EventDays(first: Self.now, last: Self.now)
            timing = [.firstDay, .lastDay]
        default: timing = [.start, .duration]
        }
        let order = [.title] + timing + [.allDay, .calendar, .location, .link, .notes]
        for backwards in [false, true] {
            var walked: [EventEditorSession.Field] = []
            for _ in order {
                walked.append(editor.focusedField)
                editor.advanceFocus(backwards: backwards)
            }
            #expect(walked == (backwards ? [order[0]] + order.dropFirst().reversed() : order))
            #expect(editor.focusedField == .title)
        }
    }
}
