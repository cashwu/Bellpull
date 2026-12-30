import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Today's note from the launcher. The example numbers are the design's.
    @MainActor
    @Suite("Daily Note")
    struct DailyNoteTests {
        @Test("E8: the command returns to today's note from another one", arguments: Launch.palettes)
        func theCommandReturnsToTodaysNote(_ layout: Launch) async throws {
            // Another calendar, so a title that followed the Mac's would not name today's file.
            let preferences = ["notesEnabled": "YES", "AppleLocale": "zh_TW@calendar=roc"]
            try await EndToEnd.run(layout, preferences: preferences) { desktop in
                let editor = desktop.note
                let before = today()
                try desktop.launch("Open Daily Note")
                try editor.requireText("")
                desktop.app.typeText("Morning")
                try editor.requireText("Morning")
                desktop.command("n")
                try editor.requireText("")
                desktop.app.typeText("Another")
                try editor.requireText("Another")
                desktop.key(.escape)
                try editor.requireGone()

                try await desktop.reopen()
                try desktop.launch("Open Daily Note")
                try editor.requireText("Morning")
                try await desktop.reopen()
                try desktop.launch("Open Daily Note")
                try desktop.search().requireGone()
                try editor.requireText("Morning")

                try #require(before == today(), "Midnight passed during the test; run it again.")
                let directory = desktop.support.appending(path: "Notes")
                let files = try FileManager.default.contentsOfDirectory(
                    at: directory, includingPropertiesForKeys: nil
                ).filter { $0.pathExtension == "md" }
                let sources = try files.reduce(into: [String: String]()) {
                    $0[$1.lastPathComponent] = try String(contentsOf: $1, encoding: .utf8)
                }
                #expect(sources == ["\(before).md": "Morning", "Untitled.md": "Another"])
            }
        }

        @Test("E9: with Notes off the launcher has no such command", arguments: Launch.palettes)
        func notesOffHidesTheCommand(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, preferences: ["notesEnabled": "NO"]) { desktop in
                desktop.app.typeText("Open Daily Note")
                try desktop.search().requireText("Open Daily Note")
                try desktop.app.staticTexts["Run Shell Command"].firstMatch.requireVisible()
                try desktop.app.staticTexts["Open Daily Note"].requireGone()
            }
        }

        @Test("E10: a note that can't be read is reported, and Retry opens it once it can")
        func retryOpensTheRepairedNote() async throws {
            var file = URL(filePath: "/")
            try await EndToEnd.run(
                .expanded, preferences: ["notesEnabled": "YES"],
                prepare: { support in
                    let directory = support.appending(path: "Notes")
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    file = directory.appending(path: "\(today()).md")
                    try Data([0xFF, 0xFE, 0xFF]).write(to: file)
                }
            ) { desktop in
                try desktop.launch("Open Daily Note")
                let retry = desktop.app.buttons["Retry"]
                try retry.requireVisible()
                try desktop.app.staticTexts["Couldn't Open Note"].requireVisible()
                #expect(!desktop.note.exists)
                try Data("Repaired".utf8).write(to: file)
                try retry.clickWhenReady()
                try desktop.note.requireText("Repaired")
            }
        }

        private func today() -> String {
            let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
            return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
        }
    }
}
