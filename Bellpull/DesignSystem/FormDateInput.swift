import AppKit
import SwiftUI

/// A date or time field that joins a form's own focus order.
struct FormDateInput: NSViewRepresentable {
    @Binding var selection: Date
    @Binding var focused: Bool
    let label: String
    let elements: NSDatePicker.ElementFlags
    let calendar: Calendar
    let moveFocus: (Bool) -> Void

    @Environment(\.metrics) private var metrics
    @Environment(\.isEnabled) private var isEnabled

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> InputView {
        let view = InputView()
        view.datePickerStyle = .textField
        view.datePickerElements = elements
        view.calendar = calendar
        view.timeZone = calendar.timeZone
        view.isBezeled = false
        view.isBordered = false
        view.drawsBackground = false
        view.focusRingType = .none
        view.isContinuous = true
        view.target = context.coordinator
        view.action = #selector(Coordinator.changed(_:))
        view.onFocus = { [weak coordinator = context.coordinator] in
            guard let coordinator, !coordinator.input.focused else { return }
            coordinator.input.focused = true
        }
        view.moveFocus = { [weak coordinator = context.coordinator] backwards in
            coordinator?.input.moveFocus(backwards)
        }
        return view
    }

    func updateNSView(_ view: InputView, context: Context) {
        context.coordinator.input = self
        let font = metrics.typography.textNSFont(.body)
        if view.font != font { view.font = font }
        let color = NSColor(Theme.Colors.textPrimary)
        if view.textColor != color { view.textColor = color }
        if view.isEnabled != isEnabled { view.isEnabled = isEnabled }
        view.setAccessibilityLabel(label)
        if view.dateValue != selection { view.dateValue = selection }
        view.wantsFocus = focused
        view.updateFocus()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: InputView, context: Context) -> CGSize? {
        let intrinsic = nsView.intrinsicContentSize
        return CGSize(width: proposal.width ?? intrinsic.width, height: intrinsic.height)
    }

    final class InputView: NSDatePicker {
        var wantsFocus = false
        var onFocus: (() -> Void)?
        var moveFocus: ((Bool) -> Void)?

        override func becomeFirstResponder() -> Bool {
            guard super.becomeFirstResponder() else { return false }
            onFocus?()
            return true
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateFocus()
        }

        override func keyDown(with event: NSEvent) {
            if event.specialKey == .tab || event.specialKey == .backTab,
                event.modifierFlags.isDisjoint(with: [.command, .control, .option]), let moveFocus
            {
                moveFocus(event.specialKey == .backTab || event.modifierFlags.contains(.shift))
            } else {
                super.keyDown(with: event)
            }
        }

        func updateFocus() {
            if wantsFocus, isEnabled, currentEditor() == nil, window?.firstResponder !== self {
                window?.makeFirstResponder(self)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var input: FormDateInput

        init(_ input: FormDateInput) { self.input = input }

        @objc func changed(_ view: NSDatePicker) { input.selection = view.dateValue }
    }
}
