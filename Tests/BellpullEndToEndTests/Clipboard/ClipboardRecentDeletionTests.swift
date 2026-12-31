import Foundation
import SQLite3
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Delete Recent Clipboard Entries")
    struct ClipboardRecentDeletionTests {
        /// E11 of docs/superpowers/specs/2026-12-29-clipboard-delete-recent.md.
        @Test(arguments: Launch.palettes)
        func onlyConfirmingDeletesTheRecentUnpinnedEntries(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, preferences: ["clipboardEnabled": "YES"]) { desktop in
                desktop.app.terminate()
                try seedHistory(in: desktop.support)
                try desktop.relaunch()
                try desktop.launch("Clipboard History")
                let rows = desktop.app.scrollViews.firstMatch.staticTexts
                let recent = rows["Recent receipt"]
                let pinned = rows["Pinned receipt"]
                let old = rows["Old receipt"]
                try recent.requireVisible()

                let confirm = desktop.app.buttons["Delete"]
                try chooseLastFiveMinutes(in: desktop)
                try confirm.requireVisible()
                desktop.key(.escape)
                try confirm.requireGone()
                try recent.requireVisible()

                try chooseLastFiveMinutes(in: desktop)
                try confirm.clickWhenReady()
                try confirm.requireGone()
                try recent.requireGone()
                try pinned.requireVisible()
                try old.requireVisible()

                try desktop.relaunch()
                try desktop.launch("Clipboard History")
                try old.requireVisible()
                try pinned.requireVisible()
                try recent.requireGone()
            }
        }

        private func chooseLastFiveMinutes(in desktop: Desktop) throws {
            desktop.command("k")
            let filter = desktop.app.textFields["Search for actions…"]
            try filter.requireText("")
            desktop.app.typeText("Delete Recent")
            try desktop.button(startingWith: "Delete Recent Entries…").requireVisible()
            desktop.key(.return)
            let span = desktop.button(startingWith: "Last 5 Minutes")
            try span.requireVisible()
            try desktop.button(startingWith: "Last 24 Hours").requireVisible()
            desktop.key(.return)
            try filter.requireGone()
        }

        private func seedHistory(in support: URL) throws {
            let file = support.appending(path: "clipboard.sqlite3")
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            try #require(sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            let insert = """
                INSERT INTO items (id, kind, text, created_at, pinned_at) VALUES
                    ('\(UUID())', 'text', 'Old receipt', unixepoch() - 1200, NULL),
                    ('\(UUID())', 'text', 'Pinned receipt', unixepoch() - 2, unixepoch() - 2),
                    ('\(UUID())', 'text', 'Recent receipt', unixepoch() - 1, NULL)
                """
            try #require(sqlite3_exec(database, insert, nil, nil, nil) == SQLITE_OK)
        }
    }
}
