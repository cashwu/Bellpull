import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Handing a found file to another app. The example numbers are the design's.
    @MainActor
    @Suite("Open With")
    struct FileOpenWithTests {
        /// A web page opens in a browser by default, so TextEdit can only be the user's choice.
        private static let fileName = "zq-notes.html"
        /// Without the extension, which would make it an address to open in the browser.
        private static let query = "zq-notes"

        @Test("E4, E7: ⌘O lists the apps, and the chosen one opens the file")
        func opensInAnotherApp() async throws {
            try await run { desktop in
                let textEdit = try app("com.apple.TextEdit")
                try selectFile(desktop)
                desktop.command("o")
                let filter = desktop.app.textFields["Search for actions…"]
                try filter.requireText("")
                try desktop.button(startingWith: "Show in Finder").requireGone()
                desktop.app.typeText("TextEdit")
                try filter.requireText("TextEdit")
                try textEditRow(desktop).requireVisible()
                defer { textEdit.terminate() }
                desktop.key(.return)
                try desktop.search().requireGone()
                try #require(textEdit.windows[Self.fileName].waitForExistence(timeout: 20))
            }
        }

        @Test("E7: ⌘O works from the open actions menu, and Escape returns to it")
        func listFromTheMenu() async throws {
            try await run { desktop in
                try selectFile(desktop)
                desktop.command("k")
                try desktop.button(startingWith: "Show in Finder").requireVisible()
                desktop.command("o")
                try desktop.button(startingWith: "Show in Finder").requireGone()
                try textEditRow(desktop).requireVisible()
                desktop.key(.escape)
                try desktop.button(startingWith: "Show in Finder").requireVisible()
                desktop.key(.escape)
                try desktop.search().requireText(Self.query)
            }
        }

        /// Finder stands in for the terminal: its title names the folder, and no shell of the user's starts.
        @Test("E5: ⌘T opens the folder a file is in with the chosen app")
        func opensContainingFolder() async throws {
            try await run(terminal: "com.apple.finder") { desktop in
                let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
                let window = finder.windows[desktop.home.lastPathComponent]
                try selectFile(desktop)
                desktop.command("t")
                try desktop.search().requireGone()
                try #require(window.waitForExistence(timeout: 20))
                window.buttons[XCUIIdentifierCloseWindow].click()
            }
        }

        @Test("E8: neither chord does anything on a command")
        func commandsIgnoreTheChords() async throws {
            try await run { desktop in
                try desktop.find("Calculator History")
                desktop.command("o")
                desktop.command("t")
                try desktop.search().requireText("Calculator History")
                #expect(!desktop.app.textFields["Search for actions…"].exists)
            }
        }

        /// A favorite needs neither an index nor Full Disk Access to be found.
        private func run(
            terminal: String = "com.apple.Terminal", _ steps: @MainActor (Desktop) async throws -> Void
        ) async throws {
            try await EndToEnd.run(
                .expanded, preferences: ["fileSearchEnabled": "YES", "fileSearchTerminal": terminal],
                saved: { ["favoriteApps": [file(in: $0).absoluteString]] }
            ) { desktop in
                try Data("Notes".utf8).write(to: file(in: desktop.home))
                try await steps(desktop)
            }
        }

        private func selectFile(_ desktop: Desktop) throws {
            desktop.app.typeText(Self.query)
            try desktop.search().requireText(Self.query)
            try desktop.app.staticTexts[Self.fileName].requireVisible()
            try desktop.button(startingWith: "Open File").requireVisible()
        }

        /// Apps are listed under the Mac's language, whichever one the test app runs in.
        private func textEditRow(_ desktop: Desktop) -> XCUIElement {
            desktop.app.buttons.matching(NSPredicate(format: "label IN %@", ["TextEdit", "文字編輯"])).firstMatch
        }

        private func file(in home: URL) -> URL { home.appending(path: Self.fileName) }

        /// The user's own windows are not the test's to close, so an app already open is left alone.
        private func app(_ bundleID: String) throws -> XCUIApplication {
            try #require(
                NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty,
                "Quit \(bundleID) before running this test")
            return XCUIApplication(bundleIdentifier: bundleID)
        }
    }
}
