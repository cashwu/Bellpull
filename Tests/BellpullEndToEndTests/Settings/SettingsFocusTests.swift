import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Settings Focus")
    struct SettingsFocusTests: DrivesSettings {
        @Test func panesOpenWithNothingFocusedUntilTab() async throws {
            try await run { desktop, main in
                let settings = desktop.app
                desktop.command(",")
                try await drive(settings, notBeing: main, showing: "General")
                #expect(!focusedControl(in: settings).exists)
                for (route, title) in [("clipboard", "Clipboard"), ("ai", "AI"), ("general", "General")] {
                    try await open("settings/\(route)")
                    try await drive(settings, notBeing: main, showing: title)
                    #expect(!focusedControl(in: settings).exists, "\(title)")
                }

                // Also shows that the check above can see focus at all.
                settings.typeKey(.tab, modifierFlags: [])
                try focusedControl(in: settings).requireVisible()
            }
        }

        @Test func aSearchBeingTypedGoesOnAfterHidingSettings() async throws {
            try await run { desktop, main in
                let settings = desktop.app
                desktop.command(",")
                try await drive(settings, notBeing: main, showing: "General")
                settings.typeKey("f", modifierFlags: .command)
                settings.typeText("clip")
                let field = settings.searchFields.firstMatch
                try field.requireText("clip")

                let window = try #require(instances.first { $0 != main })
                window.hide()
                try await waitFor { window.isHidden }
                window.unhide()
                window.activate()
                try await waitFor { !window.isHidden && window.isActive }
                try await drive(settings, being: window, showing: "General")
                settings.typeText("board")
                try field.requireText("clipboard")
            }
        }

        /// Groups and cells don't count: macOS marks every sidebar row, and the window's whole content while
        /// no control has focus.
        private func focusedControl(in app: XCUIApplication) -> XCUIElement {
            app.windows.firstMatch.descendants(matching: .any).matching(
                NSPredicate(
                    format: "hasKeyboardFocus == true AND NOT (elementType IN %@)",
                    [XCUIElement.ElementType.group, .cell].map(\.rawValue))
            ).firstMatch
        }

        private func run(
            _ steps: @MainActor (Desktop, NSRunningApplication) async throws -> Void
        ) async throws {
            // Settings' process misses the launch arguments, so its language is saved instead.
            try await EndToEnd.run(.expanded, saved: { _ in ["AppleLanguages": ["en"]] }) { desktop in
                let main = try #require(instances.first)
                try await closingSettings(in: desktop) { try await steps($0, main) }
            }
        }
    }
}
