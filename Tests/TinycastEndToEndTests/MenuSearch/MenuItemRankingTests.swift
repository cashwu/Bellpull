import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Running a real menu item and finding it first the next time. E18 of the design.
    @MainActor
    @Suite(
        "Menu Item Ranking",
        // The same grant, and so the same switch, as the Command-Escape test.
        .enabled(if: EndToEnd.testCommandEscape, "Needs Accessibility for Tinycast Dev E2E."))
    struct MenuItemRankingTests {
        @Test("E18: an item that was run leads the list for its app, and only there")
        func aUsedItemLeads() async throws {
            // The user's own documents are not the test's to change.
            try #require(
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").isEmpty,
                "Quit TextEdit before running this test")
            try await EndToEnd.run(.expanded, preferences: ["navigationEnabled": "YES"]) { desktop in
                let textEdit = XCUIApplication(bundleIdentifier: "com.apple.TextEdit")
                textEdit.launchArguments = [
                    "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES",
                    "-NSQuitAlwaysKeepsWindows", "NO",
                    "-NSShowAppCentricOpenPanelInsteadOfUntitledFile", "NO"
                ]
                textEdit.launch()
                defer { textEdit.terminate() }
                // Not by name: it is “Untitled 2” on a Mac that keeps an unsaved document.
                try textEdit.windows.firstMatch.requireVisible()
                let list = desktop.search("menuSearch")

                try await openMenuSearch(in: desktop, showing: "TextEdit")
                #expect(!header("Frequently Used", in: desktop).exists)
                desktop.app.typeText("wrap to page")
                try list.requireText("wrap to page")
                try desktop.app.staticTexts["Wrap to Page"].requireVisible()
                desktop.key(.return)
                try list.requireGone()

                // Another app first, while TextEdit still has its record.
                XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
                try await openMenuSearch(in: desktop, showing: "Finder")
                #expect(!header("Frequently Used", in: desktop).exists)
                desktop.key(.escape)
                try list.requireGone()

                // The item now reads “Wrap to Window” and is the same by its shortcut.
                textEdit.activate()
                try await openMenuSearch(in: desktop, showing: "Frequently Used")
                try desktop.app.staticTexts["Wrap to Window"].requireVisible()
                try desktop.action("Reset Ranking")
                try header("Frequently Used", in: desktop).requireGone()
            }
        }

        /// A section header reads “File (12 items)”.
        private func header(_ title: String, in desktop: Desktop) -> XCUIElement {
            desktop.app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", title + " (", title + " (")
            ).firstMatch
        }

        /// Returns once `section`, the list’s first, is there. Ones further down may not be built,
        /// and until then the menus may still be being read.
        private func openMenuSearch(in desktop: Desktop, showing section: String) async throws {
            try await desktop.reopen()
            try desktop.launch("Search Menu Bar Items")
            try desktop.search("menuSearch").requireText("")
            try header(section, in: desktop).requireVisible()
        }
    }
}
