import Foundation
import SQLite3
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Deleting a chat and getting it back. The example numbers are the design's.
    @MainActor
    @Suite("Recently Deleted Chats")
    struct ChatRecentlyDeletedTests {
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"

        @Test("E10, E11: the window deletes, restores and erases a chat, and Cancel keeps it")
        func theWindowRestoresAndErases() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                try await startChats(["beta", "alpha"], in: desktop)
                let list = app.outlines.firstMatch
                let entry = app.buttons["Recently Deleted"]

                try delete("alpha", from: list, in: app, confirming: "Cancel")
                try list.staticTexts["alpha"].requireVisible()
                try entry.requireGone()

                try delete("alpha", from: list, in: app, confirming: "Delete")
                try list.staticTexts["alpha"].requireGone()
                try entry.clickWhenReady()
                try list.staticTexts["alpha"].requireVisible()
                try list.staticTexts["beta"].requireGone()
                try list.buttons["Restore Chat"].clickWhenReady()
                try control("No Recently Deleted Chats", in: app).requireVisible()
                desktop.key(.escape)
                try list.staticTexts["alpha"].requireVisible()
                try entry.requireGone()

                try delete("alpha", from: list, in: app, confirming: "Delete")
                try entry.clickWhenReady()
                list.staticTexts["alpha"].rightClick()
                try app.menuItems["Delete Permanently…"].clickWhenReady()
                try app.buttons["Delete"].clickWhenReady()
                try control("No Recently Deleted Chats", in: app).requireVisible()
                try app.buttons["Back"].clickWhenReady()
                try list.staticTexts["beta"].requireVisible()
                try list.staticTexts["alpha"].requireGone()
                try entry.requireGone()
            }
        }

        @Test("E11: a chat deleted in Chat History waits in the window's Recently Deleted")
        func chatHistoryDeletesIntoTheSameList() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                desktop.key(.tab)
                try desktop.search("ai").requireText("")
                app.typeText("alpha")
                desktop.key(.return)
                try desktop.search("ai").requireText("")
                try control("Stop", in: app).requireGone()
                desktop.command("y")
                try desktop.search("aiHistory").requireText("")
                app.typeKey("x", modifierFlags: .control)
                try control("No chats yet", in: app).requireVisible()
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat-window"))
                try app.buttons["Recently Deleted"].clickWhenReady()
                try app.outlines.firstMatch.staticTexts["alpha"].requireVisible()
            }
        }

        @Test("E10: erasing everything asks first, and only the confirmed answer empties the list")
        func erasingEverythingAsksFirst() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                let list = app.outlines.firstMatch
                try await startChats(["beta", "alpha"], in: desktop)
                for title in ["beta", "alpha"] {
                    try delete(title, from: list, in: app, confirming: "Delete")
                    try list.staticTexts[title].requireGone()
                }
                try app.buttons["Recently Deleted"].clickWhenReady()
                try app.buttons["Delete All Permanently…"].clickWhenReady()
                try app.buttons["Cancel"].clickWhenReady()
                try list.staticTexts["alpha"].requireVisible()
                try list.staticTexts["beta"].requireVisible()
                try app.buttons["Delete All Permanently…"].clickWhenReady()
                try app.buttons["Delete All"].clickWhenReady()
                try control("No Recently Deleted Chats", in: app).requireVisible()
            }
        }

        @Test("E5: opening Recently Deleted clears a chat deleted over 30 days ago")
        func openingTheListClearsTheExpired() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                let list = app.outlines.firstMatch
                try await startChats(["beta", "alpha"], in: desktop)
                try delete("alpha", from: list, in: app, confirming: "Delete")
                try app.buttons["Recently Deleted"].requireVisible()
                try ageDeletions(byDays: 31, in: desktop)
                try app.buttons["Recently Deleted"].clickWhenReady()
                try control("No Recently Deleted Chats", in: app).requireVisible()
            }
        }

        // MARK: Setup

        private func startChats(_ lines: [String], in desktop: Desktop) async throws {
            let app = desktop.app
            try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat-window"))
            let composer = app.textViews["Message"]
            try composer.requireText("")
            for line in lines {
                desktop.command("n")
                app.typeText(line)
                desktop.key(.return)
                try composer.requireText("")
                try control("Stop Response", in: app).requireGone()
            }
        }

        private func ageDeletions(byDays days: Int, in desktop: Desktop) throws {
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            let path = desktop.support.appending(path: "ai-chats.sqlite3").path
            try #require(sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            let sql = "UPDATE conversation_deletions SET deleted_at = deleted_at - \(days * 86_400)"
            try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
            try #require(sqlite3_changes(database) == 1)
        }

        /// The only provider is an address on this Mac where nothing listens, so every reply fails.
        private var preferences: [String: Any] {
            let connection = """
                [{"id":"\(Self.connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:9/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(Self.connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"], "aiConnections": Data(connection.utf8),
                "aiDefaultModel": Data(model.utf8)
            ]
        }

        private func delete(
            _ title: String, from list: XCUIElement, in app: XCUIElement, confirming answer: String
        ) throws {
            try list.staticTexts[title].requireVisible()
            list.staticTexts[title].rightClick()
            try app.menuItems["Delete Chat…"].clickWhenReady()
            try app.buttons[answer].clickWhenReady()
        }

        private func control(_ title: String, in app: XCUIElement) -> XCUIElement {
            app.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }
    }
}
