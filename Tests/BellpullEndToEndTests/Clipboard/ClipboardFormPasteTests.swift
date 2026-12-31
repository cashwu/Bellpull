import AppKit
import SQLite3
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Clipboard Form Paste")
    struct ClipboardFormPasteTests {
        @Test(
            "E17: Return pastes the entry over the form's selection",
            .enabled(if: EndToEnd.testClipboard, "Pasting writes to the Mac clipboard, which must be empty."),
            arguments: Launch.palettes)
        func anEntryPastesIntoTheForm(_ layout: Launch) async throws {
            try await run(layout) { desktop, link in
                try requireEmptyClipboard()
                defer { clearSample() }
                desktop.key(.return)
                try link.requireText("https://a.com/?q=abc&n=1")
                desktop.app.typeText("d")
                try link.requireText("https://a.com/?q=abcd&n=1")
                try desktop.app.textFields["Quicklink name"].requireText("Wiki")
            }
        }

        @Test(
            "E20, E22, R15: copying, ⌥↵ and plain text return to the form, pasting as ⌘V does",
            .enabled(if: EndToEnd.testClipboard, "Pasting writes to the Mac clipboard, which must be empty."),
            arguments: Launch.palettes)
        func everyPasteAndCopyReturnsToTheForm(_ layout: Launch) async throws {
            try await run(layout) { desktop, link in
                try requireEmptyClipboard()
                defer { clearSample() }
                desktop.key(.return, .command)
                try link.requireText("https://a.com/?q=XX&n=1")
                try await openHistory(desktop)
                desktop.key(.return, .option)
                try link.requireText("https://a.com/?q=abc&n=1")

                let name = desktop.app.textFields["Quicklink name"]
                desktop.key(.tab)
                desktop.command("a")
                try await openHistory(desktop)
                desktop.key(.downArrow)
                desktop.key(.return, [.control, .command])
                try name.requireText("first second")
                desktop.command("a")
                desktop.app.typeText("z")
                try name.requireText("z")
                desktop.command("a")
                desktop.command("v")
                try name.requireText("first second")
            }
        }

        @Test("E18: Escape gives back the form with its selection", arguments: Launch.palettes)
        func escapeReturnsToTheForm(_ layout: Launch) async throws {
            try await run(layout) { desktop, link in
                desktop.key(.escape)
                try link.requireText("https://a.com/?q=XX&n=1")
                try desktop.app.textFields["Quicklink name"].requireText("Wiki")
                desktop.app.typeText("Y")
                try link.requireText("https://a.com/?q=Y&n=1")
            }
        }

        /// Clipboard History over an unsaved quicklink whose link has `XX` selected, on the entry `abc`.
        private func run(
            _ layout: Launch, _ steps: @MainActor (Desktop, XCUIElement) async throws -> Void
        ) async throws {
            let preferences = ["clipboardEnabled": "YES", "quicklinksEnabled": "YES"]
            try await EndToEnd.run(layout, preferences: preferences) { desktop in
                desktop.app.terminate()
                try seedHistory(in: desktop.support)
                try desktop.relaunch()
                try desktop.launch("Create Quicklink")
                let link = desktop.app.textViews["Quicklink link"]
                try link.requireText("")
                desktop.key(.tab)
                desktop.app.typeText("Wiki")
                try desktop.app.textFields["Quicklink name"].requireText("Wiki")
                desktop.key(.tab, .shift)
                desktop.app.typeText("https://a.com/?q=XX&n=1")
                try link.requireText("https://a.com/?q=XX&n=1")
                for _ in "&n=1" { desktop.key(.leftArrow) }
                for _ in "XX" { desktop.key(.leftArrow, .shift) }

                try await openHistory(desktop)
                try desktop.button(startingWith: "Paste").requireVisible()
                #expect(!desktop.button(startingWith: "Paste to").exists)
                try await steps(desktop, link)
            }
        }

        private func openHistory(_ desktop: Desktop) async throws {
            let url = try #require(URL(string: "tinycast-dev-e2e://command/clipboard-history"))
            try await desktop.reopen(url: url)
            try desktop.search("clipboard").requireText("")
            try desktop.app.scrollViews.firstMatch.staticTexts["abc"].firstMatch.requireVisible()
        }

        // swiftlint:disable:next test_shared_pasteboard
        private var board: NSPasteboard { .general }

        private func requireEmptyClipboard() throws {
            try #require(
                board.types?.isEmpty != false,
                "This check requires an empty clipboard and never replaces existing items.")
        }

        /// Leaves a copy made meanwhile alone.
        private func clearSample() {
            guard ["abc", "first\nsecond"].contains(board.string(forType: .string)) else { return }
            board.prepareForNewContents(with: .currentHostOnly)
        }

        /// Rows list newest first by insertion, so `abc` comes last here.
        private func seedHistory(in support: URL) throws {
            let file = support.appending(path: "clipboard.sqlite3")
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            try #require(sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            let insert = """
                INSERT INTO items (id, kind, text, created_at) VALUES
                    ('\(UUID())', 'text', 'first' || char(10) || 'second', unixepoch() - 2),
                    ('\(UUID())', 'text', 'abc', unixepoch() - 1)
                """
            try #require(sqlite3_exec(database, insert, nil, nil, nil) == SQLITE_OK)
        }
    }
}
