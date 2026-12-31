import Foundation
import SQLite3
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Rename Clipboard Entries")
    struct ClipboardRenameTests {
        // E15 of docs/superpowers/specs/2026-12-29-clipboard-rename.md, in short cases:
        // waits have returned at once about 30 seconds into a longer one.

        @Test(arguments: Launch.palettes)
        func onlySavingShowsTheNameInPlaceOfTheContent(_ layout: Launch) async throws {
            try await runWithHistory(layout) { desktop in
                let rows = desktop.app.scrollViews.firstMatch.staticTexts
                let content = rows["Cobalt receipt"]
                let name = rows["Office address"]
                let field = desktop.app.textFields["clipboard-name.field"]

                desktop.app.typeKey("e", modifierFlags: [.command, .option])
                try field.requireText("")
                desktop.app.typeText("Office address")
                try field.requireText("Office address")
                desktop.key(.escape)
                try field.requireGone()
                try content.requireVisible()
                try name.requireGone()

                try rename(to: "Office address", in: desktop)
                try name.requireVisible()
                try content.requireGone()
                try rows["Amber receipt"].requireVisible()
                // The row and the Information block, then the Actions title as well.
                let shown = desktop.app.staticTexts.matching(identifier: "Office address")
                try desktop.app.staticTexts["Name"].requireVisible()
                #expect(shown.count == 2)
                desktop.command("k")
                try desktop.button(startingWith: "Rename Entry").requireVisible()
                #expect(shown.count == 3)
            }
        }

        @Test(arguments: Launch.palettes)
        func everyKindOfEntryOffersRenaming(_ layout: Launch) async throws {
            try await runWithHistory(layout) { desktop in
                for _ in ["Amber receipt", "an image", "a file"] {
                    desktop.key(.downArrow)
                    desktop.command("k")
                    try desktop.button(startingWith: "Rename Entry").requireVisible()
                    desktop.key(.escape)
                    try desktop.button(startingWith: "Rename Entry").requireGone()
                }
            }
        }

        @Test(arguments: Launch.palettes)
        func theNameFindsTheEntryAfterARelaunch(_ layout: Launch) async throws {
            try await runWithHistory(layout) { desktop in
                try rename(to: "Office address", in: desktop)
                try desktop.relaunch()
                try desktop.launch("Clipboard History")
                let rows = desktop.app.scrollViews.firstMatch.staticTexts
                try rows["Office address"].requireVisible()
                desktop.app.typeText("office")
                try desktop.search("clipboard").requireText("office")
                try rows["Office address"].requireVisible()
                try rows["Amber receipt"].requireGone()
                try desktop.action("Rename Entry")
                try desktop.app.textFields["clipboard-name.field"].requireText("Office address")
            }
        }

        private func runWithHistory(_ layout: Launch, _ steps: @MainActor (Desktop) throws -> Void) async throws {
            try await EndToEnd.run(layout, preferences: ["clipboardEnabled": "YES"]) { desktop in
                desktop.app.terminate()
                try seedHistory(in: desktop.support)
                try desktop.relaunch()
                try desktop.launch("Clipboard History")
                try desktop.app.scrollViews.firstMatch.staticTexts["Cobalt receipt"].requireVisible()
                try steps(desktop)
            }
        }

        private func rename(to name: String, in desktop: Desktop) throws {
            let field = desktop.app.textFields["clipboard-name.field"]
            desktop.app.typeKey("e", modifierFlags: [.command, .option])
            try field.requireText("")
            desktop.app.typeText(name)
            desktop.key(.return)
            try field.requireGone()
        }

        private func seedHistory(in support: URL) throws {
            let file = support.appending(path: "clipboard.sqlite3")
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            try #require(sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            let insert = """
                INSERT INTO items (id, kind, text, created_at) VALUES
                    ('\(UUID())', 'file', '\(file.path)', unixepoch() - 4),
                    ('\(UUID())', 'image', NULL, unixepoch() - 3),
                    ('\(UUID())', 'text', 'Amber receipt', unixepoch() - 2),
                    ('\(UUID())', 'text', 'Cobalt receipt', unixepoch() - 1)
                """
            try #require(sqlite3_exec(database, insert, nil, nil, nil) == SQLITE_OK)
        }
    }
}
