import Foundation
import SQLite3
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Something found in a list, taken to Quick AI. The example numbers are the design's.
    @MainActor
    @Suite("Ask AI About Content")
    struct ChatContentTests {
        private static let text = "The sky is blue."

        @Test("E1: a clipboard entry waits in Quick AI, and only Return sends it with the question")
        func anEntryIsAskedAbout() async throws {
            let server = try await ReplyServer.start(reply: "Blue sky")
            defer { server.stop() }
            try await run(port: server.port, history: [("text", Self.text)]) { desktop in
                try await openHistory(showing: Self.text, in: desktop)
                try desktop.action("Ask AI")
                let field = desktop.search("ai")
                try field.requireText("")
                try control("Attached \(Self.text)", in: desktop.app).requireVisible()
                desktop.app.typeText("why")
                try field.requireText("why")
                #expect(!server.asked(Self.text))

                desktop.key(.return)
                try field.requireText("")
                try desktop.button(startingWith: "Paste").requireVisible()
                let question = "Attached clipboard text: \(Self.text)\n```\n\(Self.text)\n```\n\nwhy"
                #expect(server.turns(asking: question).map(\.texts) == [[question]])
            }
        }

        @Test("E3: a note's row button attaches the note, with what was just typed")
        func aNoteIsAskedAbout() async throws {
            try await run { desktop in
                try desktop.launch("Create Note")
                try desktop.note.requireText("")
                desktop.app.typeText(Self.text)
                try desktop.note.requireText(Self.text)
                desktop.command("p")
                try desktop.app.textFields["Search Notes"].requireVisible()
                let row = control(
                    Self.text,
                    in: desktop.app.scrollViews.containing(
                        NSPredicate(format: "label == %@", Self.text)
                    ).firstMatch)
                try row.requireVisible()
                row.hover()
                // The row's buttons are its accessibility actions instead, which XCUITest cannot press.
                // From the right: Trash, Copy Deeplink, Ask AI, each 16 points wide and 10 apart.
                row.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                    .withOffset(CGVector(dx: -(8 + 2 * 26 + 8), dy: 0)).click()
                try desktop.search("ai").requireText("")
                try control("Attached \(Self.text).md", in: desktop.app).requireVisible()
            }
        }

        @Test("E9: picked from Quick AI's menu, the typed line is there afterwards, with an entry or without")
        func quickAIComesBack() async throws {
            try await run(history: [("text", Self.text)]) { desktop in
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
                let field = desktop.search("ai")
                try field.requireText("")
                desktop.app.typeText("abc")
                try chooseClipboard(in: desktop)
                desktop.key(.escape)
                try field.requireText("abc")
                #expect(!control("Attached \(Self.text)", in: desktop.app).exists)

                try chooseClipboard(in: desktop)
                // Neither pastes nor leaves: both would close or replace the list.
                desktop.key(.return, .command)
                desktop.key(.return, .option)
                desktop.key(.tab)
                try desktop.button(startingWith: "Attach to Chat").requireVisible()
                desktop.key(.return)
                try control("Attached \(Self.text)", in: desktop.app).requireVisible()
                try field.requireText("abc")
                desktop.app.typeText("d")
                try field.requireText("abcd")
            }
        }

        @Test("E10: picked from the AI Chat window, the entry joins its chat and the palette closes")
        func theWindowComesBack() async throws {
            try await run(history: [("text", Self.text)]) { desktop in
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat-window"))
                let window = desktop.app.windows["New Chat"]
                let composer = window.textViews["Message"]
                try composer.requireVisible()
                desktop.app.typeText("abc")
                try composer.requireText("abc")
                desktop.command("a", shift: true)
                let item = desktop.app.menuItems["Clipboard History…"].firstMatch
                try item.requireVisible()
                item.click()
                try desktop.button(startingWith: "Attach to Chat").requireVisible()
                desktop.key(.return)
                try desktop.search("clipboard").requireGone()
                try control("Attached \(Self.text)", in: window).requireVisible()
                desktop.app.typeText("d")
                try composer.requireText("abcd")
            }
        }

        @Test("E17: while a chat picks, nothing copies the entry's text or path")
        func pickingOffersNoCopy() async throws {
            // Not a real picture, so that a copy that does get through finds nothing to write.
            try await run(history: [("file", "picture.png")]) { desktop in
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
                try desktop.search("ai").requireText("")
                try chooseClipboard(in: desktop)
                desktop.command("t", shift: true)
                desktop.command("k")
                try desktop.button(startingWith: "Show in Finder").requireVisible()
                #expect(desktop.button(startingWith: "Attach to Chat").exists)
                #expect(!desktop.button(startingWith: "Copy").exists)
            }
        }

        @Test("E7: a file no chat takes is explained over the list, and no chat opens")
        func anUnsupportedFileIsExplained() async throws {
            try await run(history: [("file", "archive.zip")]) { desktop in
                try await openHistory(showing: "archive.zip", in: desktop)
                try desktop.action("Ask AI")
                try desktop.app.staticTexts["Can't attach .zip files — only images, PDFs and text."]
                    .requireVisible()
                #expect(!desktop.search("ai").exists)
                try desktop.search("clipboard").requireText("")
            }
        }

        private func run(
            port: UInt16 = 9, history: [(kind: String, text: String)] = [],
            _ steps: @MainActor (Desktop) async throws -> Void
        ) async throws {
            try await EndToEnd.run(
                .expanded, preferences: ["clipboardEnabled": "YES"], saved: { _ in preferences(port: port) }
            ) { desktop in
                if !history.isEmpty {
                    desktop.app.terminate()
                    try seed(history, in: desktop.support)
                    try desktop.relaunch()
                }
                try await steps(desktop)
            }
        }

        private func openHistory(showing text: String, in desktop: Desktop) async throws {
            try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/clipboard-history"))
            try desktop.search("clipboard").requireText("")
            try desktop.app.scrollViews.firstMatch.staticTexts[text].firstMatch.requireVisible()
        }

        private func chooseClipboard(in desktop: Desktop) throws {
            desktop.command("a", shift: true)
            let item = desktop.button(startingWith: "Clipboard History…")
            try item.requireVisible()
            item.click()
            try desktop.search("clipboard").requireText("")
            try desktop.button(startingWith: "Attach to Chat").requireVisible()
        }

        private func seed(_ history: [(kind: String, text: String)], in support: URL) throws {
            let file = support.appending(path: "clipboard.sqlite3")
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            try #require(sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            for entry in history {
                // A file entry is its path, and the file is there so that only its kind is refused.
                let path = support.appending(path: entry.text)
                if entry.kind == "file" { try Data("PK".utf8).write(to: path) }
                let text = entry.kind == "file" ? path.path : entry.text
                let insert = """
                    INSERT INTO items (id, kind, text, created_at) VALUES
                        ('\(UUID())', '\(entry.kind)', '\(text)', unixepoch() - 1)
                    """
                try #require(sqlite3_exec(database, insert, nil, nil, nil) == SQLITE_OK)
            }
        }

        /// The only provider is on this Mac; nothing listens on the default port, the discard one.
        private func preferences(port: UInt16) -> [String: Any] {
            let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connections = """
                [{"id":"\(connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true, "notesEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"],
                "aiConnections": Data(connections.utf8), "aiDefaultModel": Data(model.utf8)
            ]
        }

        private func control(_ title: String, in element: XCUIElement) -> XCUIElement {
            element.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }
    }
}
