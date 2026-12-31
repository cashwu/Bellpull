import Foundation
import SQLite3
import Testing
import XCUIAutomation

extension DesktopTests {
    /// A follow-up in a saved chat whose question had files. The example number is the design's.
    @MainActor
    @Suite("Earlier Chat Attachments")
    struct ChatEarlierAttachmentTests {
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
        private static let file = "Attached file: a.txt\n```txt\nalpha\n```\n\nLook"
        /// A real picture, since the transcript draws it.
        private static let picture =
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="

        @Test("E14: a model that takes images gets the earlier image and file again")
        func aFollowUpCarriesTheEarlierFiles() async throws {
            let server = try await followUp(provider: "openAICompatible", card: "2 · ")
            #expect(server.turns(asking: "And?").map(\.texts) == [[Self.file, "Yes", "And?"], [Self.file, "Yes", "And?"]])
            let images = [["data:image/png;base64," + Self.picture], [], []]
            #expect(server.images(asking: "And?") == [images, images])
        }

        @Test("E14: a model that takes no images gets the file and is told an image is missing")
        func aTextOnlyModelIsToldWhatIsMissing() async throws {
            let server = try await followUp(provider: "openRouter", card: "1 of 2 · ")
            let first = Self.file + "\n\n[Attachments not included with this request: 1 image]"
            #expect(server.turns(asking: "And?").map(\.texts) == [[first, "Yes", "And?"], [first, "Yes", "And?"]])
            #expect(server.images(asking: "And?") == [[[], [], []], [[], [], []]])
        }

        // MARK: Setup

        /// Opens the saved chat in the window, reads the context card, asks "And?" and asks it again.
        private func followUp(
            provider: String, card: String, sourceLocation: SourceLocation = #_sourceLocation
        ) async throws -> ReplyServer {
            let server = try await ReplyServer.start(reply: "Indeed")
            defer { server.stop() }
            let saved = preferences(provider: provider, port: server.port)
            try await EndToEnd.run(.expanded, saved: { _ in saved }, prepare: saveChat) { desktop in
                let app = desktop.app
                try await desktop.reopen(url: URL(string: "tinycast-dev-e2e://command/ai-chat-window"))
                let composer = app.textViews["Message"]
                try composer.requireText("")
                try app.outlines.firstMatch.staticTexts["Look"].clickWhenReady()
                try control("Attached file a.txt", in: app).requireVisible()

                let gauge = app.descendants(matching: .any).matching(
                    NSPredicate(format: "label BEGINSWITH %@", "Context ")
                ).firstMatch
                try gauge.requireVisible()
                gauge.hover()
                try app.staticTexts["Earlier attachments"].requireVisible()
                try app.staticTexts.matching(
                    NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", card, card)
                ).firstMatch.requireVisible()

                // The sidebar keeps the keys after a click there. By place, as text views read as disabled.
                composer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
                app.typeText("And?")
                try composer.requireText("And?")
                desktop.key(.return)
                try control("Indeed", in: app).requireVisible()
                try control("Stop Response", in: app).requireGone()
                desktop.command("r")
                let deadline = ContinuousClock.now + .seconds(5)
                while server.turns(asking: "And?").count < 2, ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(20))
                }
            }
            return server
        }

        /// The only provider is on this Mac. OpenRouter is the one whose models may take no images.
        private func preferences(provider: String, port: UInt16) -> [String: Any] {
            let connections = """
                [{"id":"\(Self.connection)","name":"Local","provider":"\(provider)",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(Self.connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"], "aiConnections": Data(connections.utf8),
                "aiDefaultModel": Data(model.utf8)
            ]
        }

        /// Written as the app stores it; the app adds the tables this leaves out.
        private func saveChat(_ support: URL) throws {
            let now = Date().timeIntervalSince1970
            let chat = UUID().uuidString
            let question = UUID().uuidString
            let image = try #require(Data(base64Encoded: Self.picture))
            let hex = image.map { String(format: "%02x", $0) }.joined()
            let sql = """
                CREATE TABLE conversations(id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL,
                  preview TEXT NOT NULL, created_at REAL NOT NULL, updated_at REAL NOT NULL,
                  message_count INTEGER NOT NULL);
                CREATE TABLE messages(id TEXT PRIMARY KEY NOT NULL,
                  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
                  position INTEGER NOT NULL, role TEXT NOT NULL, text TEXT NOT NULL,
                  state TEXT NOT NULL, sent_at REAL NOT NULL);
                CREATE TABLE message_images(
                  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
                  position INTEGER NOT NULL, mime_type TEXT NOT NULL, data BLOB NOT NULL,
                  PRIMARY KEY(message_id, position));
                CREATE TABLE message_documents(
                  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
                  position INTEGER NOT NULL, name TEXT NOT NULL, mime_type TEXT NOT NULL,
                  data BLOB NOT NULL, PRIMARY KEY(message_id, position));
                INSERT INTO conversations VALUES('\(chat)', 'Look', 'Yes', \(now), \(now), 2);
                INSERT INTO messages VALUES
                  ('\(question)', '\(chat)', 0, 'user', 'Look', 'complete', \(now)),
                  ('\(UUID().uuidString)', '\(chat)', 1, 'assistant', 'Yes', 'complete', \(now));
                INSERT INTO message_images VALUES('\(question)', 0, 'image/png', x'\(hex)');
                INSERT INTO message_documents VALUES
                  ('\(question)', 0, 'a.txt', 'text/plain', CAST('alpha' AS BLOB));
                """
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            let path = support.appending(path: "ai-chats.sqlite3").path
            try #require(sqlite3_open(path, &database) == SQLITE_OK)
            try #require(
                sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK,
                "\(String(cString: sqlite3_errmsg(database)))")
        }

        private func control(_ title: String, in element: XCUIElement) -> XCUIElement {
            element.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }
    }
}
