import AppKit
import SwiftUI
import Testing

@testable import Bellpull

extension DesignSystemSuite {
    @MainActor
    @Suite("Form Date Input")
    struct FormDateInputTests {
        private final class Draft {
            var date = Date(timeIntervalSince1970: 1_830_000_000)
            var focused = false
            var movedBackwards: Bool?
        }

        private static func input(
            _ draft: Draft, elements: NSDatePicker.ElementFlags = .yearMonthDay
        ) throws -> (host: NSView, picker: FormDateInput.InputView) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
            let host = NSHostingView(
                rootView: FormDateInput(
                    selection: Binding {
                        draft.date
                    } set: {
                        draft.date = $0
                    },
                    focused: Binding {
                        draft.focused
                    } set: {
                        draft.focused = $0
                    },
                    label: "Due", elements: elements, calendar: calendar,
                    moveFocus: { draft.movedBackwards = $0 }
                )
                .frame(width: 200))
            host.setFrameSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            return (host, try #require(picker(in: host)))
        }

        private static func picker(in view: NSView) -> FormDateInput.InputView? {
            (view as? FormDateInput.InputView) ?? view.subviews.lazy.compactMap(picker(in:)).first
        }

        @Test(arguments: [NSDatePicker.ElementFlags.yearMonthDay, .hourMinute])
        func theFieldUsesTheFormSurfaceAndItsOwnCalendar(_ elements: NSDatePicker.ElementFlags) throws {
            let draft = Draft()
            let (host, picker) = try Self.input(draft, elements: elements)
            try withExtendedLifetime(host) {
                #expect(picker.datePickerElements == elements)
                #expect(picker.datePickerStyle == .textField)
                #expect(!picker.isBezeled && !picker.isBordered && !picker.drawsBackground)
                #expect(picker.accessibilityLabel() == "Due")
                #expect(picker.timeZone?.identifier == "Asia/Tokyo")
                #expect(picker.calendar?.timeZone.identifier == "Asia/Tokyo")
                #expect(picker.dateValue == draft.date)
                #expect(abs(picker.frame.height - picker.intrinsicContentSize.height) < 1)

                let chosen = draft.date.addingTimeInterval(86_400)
                picker.dateValue = chosen
                let action = try #require(picker.action)
                #expect(picker.sendAction(action, to: picker.target))
                #expect(draft.date == chosen)
            }
        }

        @Test func tabMovesThroughTheFormsFocusOrder() throws {
            let draft = Draft()
            let (host, picker) = try Self.input(draft)
            try withExtendedLifetime(host) {
                for (characters, flags, backwards) in [
                    ("\t", NSEvent.ModifierFlags(), false), ("\u{19}", .shift, true)
                ] {
                    picker.keyDown(
                        with: try #require(
                            NSEvent.keyEvent(
                                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                windowNumber: 0, context: nil, characters: characters,
                                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 48)))
                    #expect(draft.movedBackwards == backwards)
                }
            }
        }
    }
}
