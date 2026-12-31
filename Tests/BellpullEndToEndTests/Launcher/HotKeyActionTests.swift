import Testing
import XCUIAutomation

extension DesktopTests {
    /// Setting a hotkey from the actions menu. The example numbers are the design's.
    @MainActor
    @Suite("Hotkey Action")
    struct HotKeyActionTests {
        private let modifiers: XCUIElement.KeyModifierFlags = [.control, .option, .shift]

        @Test("E1, E3, E4: a hotkey is set, kept on Escape and removed", arguments: Launch.palettes)
        func aHotKeyIsSetKeptOnEscapeAndRemoved(_ layout: Launch) async throws {
            try await EndToEnd.run(layout) { desktop in
                let search = desktop.search()
                try desktop.find("Calculator History")
                try keycap(desktop).requireGone()
                try open(desktop, "Add Hotkey", isBound: false)
                desktop.key(.F18, modifiers)
                try recorder(desktop).requireGone()
                try search.requireText("Calculator History")
                try keycap(desktop).requireVisible()

                try desktop.relaunch()
                try desktop.find("Calculator History")
                try keycap(desktop).requireVisible()
                try open(desktop, "Edit Hotkey", isBound: true)
                desktop.key(.escape)
                try recorder(desktop).requireGone()
                try keycap(desktop).requireVisible()

                // The click must reach the button rather than end the recording first.
                try open(desktop, "Edit Hotkey", isBound: true)
                desktop.app.buttons["Remove"].click()
                try recorder(desktop).requireGone()
                try keycap(desktop).requireGone()
                try search.requireText("Calculator History")
                // Typing still reaches the search field once the dialog is gone.
                desktop.key(.escape)
                try search.requireText("")
            }
        }

        @Test("E6: a taken hotkey names its owner and is not saved", arguments: Launch.palettes)
        func aTakenHotKeyIsRefused(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, preferences: ["emojiEnabled": "YES"]) { desktop in
                try desktop.find("Calculator History")
                try open(desktop, "Add Hotkey", isBound: false)
                desktop.key(.F18, modifiers)
                try recorder(desktop).requireGone()
                try keycap(desktop).requireVisible()
                desktop.key(.escape)
                try desktop.find("Search Emoji & Symbols")
                try open(desktop, "Add Hotkey", isBound: false)
                desktop.key(.F18, modifiers)
                try #require(
                    recorder(desktop).wait(for: \.label, toEqual: "Calculator History", timeout: 1.4))
                desktop.key(.escape)
                try recorder(desktop).requireGone()
                try keycap(desktop).requireGone()
                desktop.key(.escape)
                try desktop.find("Calculator History")
                try keycap(desktop).requireVisible()
            }
        }

        @Test("E12: the highlight follows a suggestion its new hotkey moved away")
        func theHighlightFollowsAMovedSuggestion() async throws {
            try await EndToEnd.run(.expanded, preferences: ["emojiEnabled": "YES"]) { desktop in
                let emoji = desktop.app.staticTexts["Search Emoji & Symbols"]
                try emoji.requireVisible()
                let before = emoji.frame.midY
                try open(desktop, "Add Hotkey", isBound: false)
                try #require(desktop.app.staticTexts["Hotkey for Search Emoji & Symbols"].exists)
                desktop.key(.F18, modifiers)
                try recorder(desktop).requireGone()
                try keycap(desktop).requireVisible()
                #expect(emoji.frame.midY > before)
                desktop.key(.return)
                try desktop.search("emoji").requireVisible()
            }
        }

        /// XCUITest types into the app itself, so the system-wide press is left to a manual check.
        private func keycap(_ desktop: Desktop) -> XCUIElement { desktop.app.staticTexts["F18"] }

        private func recorder(_ desktop: Desktop) -> XCUIElement {
            desktop.app.descendants(matching: .any)["hotkey.recorder"]
        }

        private func open(_ desktop: Desktop, _ action: String, isBound: Bool) throws {
            try desktop.action(action)
            try recorder(desktop).requireVisible()
            #expect(desktop.app.buttons["Remove"].exists == isBound)
        }
    }
}
