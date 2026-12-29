import AppKit
import SwiftUI
import Testing

@testable import Tinycast

@MainActor
@Suite("Event editor focus")
struct EventEditorFocusTests {
    /// SwiftUI hands out focus only in a key window; this one says so without being shown.
    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var canBecomeKey: Bool { true }
    }

    @Test(
        "R1: a date field clicked from any control takes the keys, and the control can take them back",
        arguments: [EventEditorSession.Field.title, .start, .duration, .allDay, .calendar, .notes])
    func aClickedDateFieldKeepsTheKeys(from field: EventEditorSession.Field) async throws {
        let scratch = try ScratchDefaults("event-focus")
        let store = CalendarStore(
            settings: AppSettings(defaults: scratch.defaults, domain: scratch.name),
            readsEvents: true, defaults: scratch.defaults, readAccess: { .granted }, read: { _, _ in })
        let editor = EventEditorSession()
        editor.draft.chosenStart = Date(timeIntervalSinceReferenceDate: 0)
        let window = KeyWindow(
            contentRect: NSRect(x: 0, y: 0, width: 750, height: 900), styleMask: .borderless,
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil }
        let host = NSHostingView(
            rootView: EventEditorView(
                editor: editor, openMenuCorner: nil, openInputMenu: { _, _, _ in }, onClose: {}
            )
            .environment(PaletteState())
            .environment(store))
        window.contentView = host
        try await settle(host)
        editor.focusedField = field
        try await settle(host)

        let picker = try #require(datePicker(in: host))
        window.makeFirstResponder(picker)
        try await settle(host)
        #expect(window.firstResponder === picker)
        #expect(editor.focusedField == .startDate)

        editor.focusedField = field
        try await settle(host)
        #expect(window.firstResponder !== picker)
        #expect(window.firstResponder !== window)
    }

    private func settle(_ host: NSView) async throws {
        for _ in 0..<8 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    private func datePicker(in view: NSView) -> NSDatePicker? {
        (view as? NSDatePicker) ?? view.subviews.lazy.compactMap(datePicker(in:)).first
    }
}
