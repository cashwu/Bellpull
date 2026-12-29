import EventKit

extension EKEvent {
    func fill(from draft: EventDraft, now: Date) {
        title = draft.trimmedTitle
        // EventKit covers the whole of the end's day, so the last day itself is the end.
        isAllDay = draft.allDay != nil
        startDate = draft.allDay?.first ?? draft.start(from: now)
        endDate = draft.allDay?.last ?? draft.end(from: now)
        location = draft.trimmedLocation
        url = draft.url
        notes = draft.trimmedNotes
    }
}
