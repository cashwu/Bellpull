import AppKit
import SwiftUI
import Testing

@testable import Bellpull

extension SettingsSuite {
    /// Each window is fully transparent and never key: AppKit picks a first responder as a window comes on
    /// screen, whether or not it becomes key. The sidebar takes focus on every Mac, so none of these
    /// depend on Keyboard navigation being on.
    @MainActor
    @Suite("Initial focus")
    struct SettingsInitialFocusTests {
        @Test func openingSettingsFocusesNothing() async throws {
            let settings = try SettingsOnScreen()
            try await settings.show()
            #expect(settings.focusedControl == nil)
        }

        /// ⌘H and back takes the window off screen and on again, where AppKit picks anew.
        @Test func comingBackFromHiddenFocusesNothing() async throws {
            let settings = try SettingsOnScreen()
            try await settings.show()
            try await settings.hideAndShow()
            #expect(settings.focusedControl == nil)
        }

        @Test func aFieldInUseKeepsFocusAcrossHiding() async throws {
            let settings = try SettingsOnScreen()
            try await settings.show()
            let search = try #require(settings.searchField)
            try #require(settings.window.makeFirstResponder(search))
            try await settings.hideAndShow()
            #expect(settings.focusedControl === search)
        }

        @Test(arguments: [false, true])
        func tabStillReachesTheControlsWithNoStopInBetween(backwards: Bool) async throws {
            let settings = try SettingsOnScreen()
            try await settings.show()
            for _ in 0..<4 {
                settings.tab(backwards: backwards)
                let control = try #require(settings.focusedControl)
                #expect(!control.bounds.isEmpty, "Stopped on \(control), which shows nothing")
            }
        }

        @Test func aPaneSwitchedToFocusesNothing() async throws {
            let pane = PaneChoice()
            let settings = SettingsOnScreen(PaneSwitch(choice: pane).opensWithoutFocus())
            try await settings.show()
            pane.showsField = true
            try await settings.settle()
            try #require(settings.textField != nil)
            #expect(settings.focusedControl == nil)
        }
    }
}

@MainActor
@Observable
private final class PaneChoice {
    var showsField = false
}

private struct PaneSwitch: View {
    let choice: PaneChoice
    @State private var text = ""

    var body: some View {
        if choice.showsField {
            Form { TextField("Name", text: $text) }.formStyle(.grouped)
        } else {
            Form { Toggle("Enabled", isOn: .constant(true)) }.formStyle(.grouped)
        }
    }
}

@MainActor
private final class SettingsOnScreen {
    let window: NSWindow

    /// About is the one pane that reads nothing of the app's; the recorder around it wants the hot keys.
    convenience init() throws {
        let scratch = try ScratchDefaults("settings-focus")
        self.init(
            SettingsRootView()
                .environment(SettingsNavigationState(tab: .about))
                .environment(HotKeyManager(defaults: scratch.defaults, center: FakeHotKeyCenter())))
    }

    init(_ content: some View) {
        let hosting = NSHostingController(rootView: content)
        hosting.sizingOptions = []
        hosting.sceneBridgingOptions = [.toolbars, .title]
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 800, height: 600))
    }

    isolated deinit {
        window.close()
    }

    /// The view that takes the keys, or nil while typing goes to the window alone.
    var focusedControl: NSView? {
        guard let view = window.firstResponder as? NSView else { return nil }
        if let editor = view as? NSTextView, editor.isFieldEditor { return editor.delegate as? NSView }
        return view.acceptsFirstResponder ? view : nil
    }

    var searchField: NSSearchField? { first(NSSearchField.self) }
    var textField: NSTextField? { first(NSTextField.self) { $0.isEditable && !($0 is NSSearchField) } }

    func show() async throws {
        window.orderFront(nil)
        try await settle()
    }

    func hideAndShow() async throws {
        window.orderOut(nil)
        try await settle()
        try await show()
    }

    func tab(backwards: Bool) {
        // Tab in a text field moves on from the field, not from the editor it borrows.
        if let editor = window.firstResponder as? NSTextView, let field = editor.delegate as? NSView {
            backwards ? window.selectKeyView(preceding: field) : window.selectKeyView(following: field)
        } else {
            backwards ? window.selectPreviousKeyView(nil) : window.selectNextKeyView(nil)
        }
    }

    func settle() async throws {
        for _ in 0..<8 {
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    private func first<T: NSView>(_ type: T.Type, where matches: @escaping (T) -> Bool = { _ in true }) -> T? {
        func search(_ view: NSView) -> T? {
            if let match = view as? T, matches(match) { return match }
            return view.subviews.lazy.compactMap(search).first
        }
        return window.contentView?.superview.flatMap(search)
    }
}
