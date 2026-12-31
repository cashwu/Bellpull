import Foundation
import Observation

@MainActor
@Observable
final class EventEditorSession: EditorSession {
    enum Field: Hashable {
        case title, start, startDate, duration, firstDay, lastDay, allDay
        case calendar, location, link, notes
    }

    let form = PaletteMode.eventEditor
    let itemID: String? = nil
    var draft = EventDraft()
    var focusedField: Field = .title
    var saveState = EditorSaveState.idle
    /// The calendar an untouched form shows; picking it again is no change.
    private let defaultCalendarID: String?

    init(defaultCalendarID: String? = nil) {
        self.defaultCalendarID = defaultCalendarID
    }

    var draftName: String { draft.title }

    var isModified: Bool {
        var draft = draft
        if draft.calendarID == defaultCalendarID { draft.calendarID = nil }
        return draft != EventDraft()
    }

    /// The fields on screen, in the order Tab walks them.
    var fields: [Field] {
        let timing: [Field] =
            if draft.allDay != nil {
                [.firstDay, .lastDay]
            } else if draft.chosenStart != nil {
                [.start, .startDate, .duration]
            } else {
                [.start, .duration]
            }
        return [.title] + timing + [.allDay, .calendar, .location, .link, .notes]
    }

    func chooseDateAndTime(now: Date, calendar: Calendar) {
        draft.chooseDateAndTime(now: now, calendar: calendar)
        focusedField = .startDate
    }

    func chooseOffset(_ minutes: Int) {
        draft.chooseOffset(minutes)
        focusedField = .start
    }

    func setAllDay(_ isAllDay: Bool, now: Date, calendar: Calendar) {
        draft.setAllDay(isAllDay, now: now, calendar: calendar)
        focusedField = .allDay
    }

    func advanceFocus(backwards: Bool) {
        let fields = fields
        let index = fields.firstIndex(of: focusedField) ?? 0
        focusedField = fields[(index + (backwards ? fields.count - 1 : 1)) % fields.count]
    }
}
