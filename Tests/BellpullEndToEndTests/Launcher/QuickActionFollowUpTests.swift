import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// A Quick Action's result carried into Quick AI. The example numbers are the design's.
    @MainActor
    @Suite("Quick Action Follow-Up")
    struct QuickActionFollowUpTests {
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
        private static let keyless = "7d2a1c74-8c2d-4d90-9e77-2f7da0209c22"
        private static let original = "The sky is blue."

        @Test("E7: Command-J opens Quick AI on the result, and a follow-up carries the original text")
        func aResultIsAskedAbout() async throws {
            let server = try await ReplyServer.start(reply: "Blue sky")
            defer { server.stop() }
            let saved = preferences(port: server.port)
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await summarizeANote(in: desktop)
                try await waitUntilEnabled(desktop.button(startingWith: "Continue in Chat"))
                desktop.command("j")
                let field = desktop.search("ai")
                try field.requireText("")
                try desktop.button(startingWith: "Continue in Chat").requireGone()
                // An app's name here would mean the note lost its place as where a paste goes.
                try desktop.button(startingWith: "Paste").requireVisible()
                #expect(!desktop.button(startingWith: "Paste to").exists)

                desktop.app.typeText("why")
                desktop.key(.return)
                try field.requireText("")
                try desktop.button(startingWith: "Paste").requireVisible()
                let sent = try #require(server.turns(asking: "why").first)
                #expect(sent.model == "chat-1")
                #expect(sent.texts == ["Summarize\n\nOriginal text:\n" + Self.original, "Blue sky", "why"])
            }
        }

        @Test("E8: with AI Chat off the result offers no chat, and Command-J leaves it open")
        func withoutChatThereIsNothingToContinueIn() async throws {
            let server = try await ReplyServer.start(reply: "Blue sky")
            defer { server.stop() }
            let saved = preferences(port: server.port, aiEnabled: false)
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await summarizeANote(in: desktop)
                let replace = desktop.button(startingWith: "Replace")
                try await waitUntilEnabled(replace)
                #expect(!desktop.button(startingWith: "Continue in Chat").exists)
                desktop.command("j")
                try desktop.search("ai").requireGone()
                // Escape reaches the panel only if ⌘J left it there.
                #expect(replace.exists)
                desktop.key(.escape)
                try replace.requireGone()
                try desktop.note.requireText(Self.original)
            }
        }

        @Test("E10: Command-J over a failed result opens no chat")
        func aFailedResultIsNotCarriedOver() async throws {
            // Nothing listens on the discard port, so the action fails.
            try await EndToEnd.run(.expanded, saved: { _ in preferences(port: 9) }) { desktop in
                try await summarizeANote(in: desktop)
                let button = desktop.button(startingWith: "Continue in Chat")
                try button.requireVisible()
                try desktop.app.staticTexts["Working…"].requireGone()
                #expect(!button.isEnabled)
                desktop.command("j")
                try desktop.search("ai").requireGone()
                #expect(button.exists)
                desktop.key(.escape)
                try button.requireGone()
            }
        }

        @Test("E11: a follow-up the chat model cannot take says why and keeps the text")
        func aRefusedFollowUpSaysWhy() async throws {
            let server = try await ReplyServer.start(reply: "Blue sky")
            defer { server.stop() }
            let saved = preferences(port: server.port, chatConnection: Self.keyless)
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await summarizeANote(in: desktop)
                try await waitUntilEnabled(desktop.button(startingWith: "Continue in Chat"))
                desktop.command("j")
                let field = desktop.search("ai")
                try field.requireText("")
                desktop.app.typeText("why")
                desktop.key(.return)
                try desktop.app.staticTexts["Add an API key in Settings."].requireVisible()
                try field.requireText("why")
                #expect(!server.asked("why"))
            }
        }

        private func summarizeANote(in desktop: Desktop) async throws {
            try desktop.launch("Create Note")
            try desktop.note.requireText("")
            desktop.app.typeText(Self.original)
            try desktop.note.requireText(Self.original)
            desktop.command("a")
            try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://search"))
            try desktop.launch("Summarize")
        }

        private func waitUntilEnabled(_ button: XCUIElement) async throws {
            try button.requireVisible()
            try #require(button.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        }

        /// Two models, so the request says whether chat's own default or the action's was asked.
        private func preferences(
            port: UInt16, aiEnabled: Bool = true, chatConnection: String = connection
        ) -> [String: Any] {
            // The second is refused for its missing key before anything is sent to it.
            let connections = """
                [{"id":"\(Self.connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["chat-1","action-1"],"visionModels":[]},\
                {"id":"\(Self.keyless)","name":"Keyless","provider":"openAICompatible",\
                "baseURL":"https://keyless.invalid/v1","models":["chat-1"],"visionModels":[]}]
                """
            func model(_ name: String, on connection: String) -> Data {
                Data(#"{"api":{"connection":"\#(connection)","model":"\#(name)"}}"#.utf8)
            }
            return [
                "AppleLanguages": ["en"], "aiEnabled": aiEnabled, "notesEnabled": true,
                "quickActionsEnabled": true, "aiDisabledRoutes": ["appleIntelligence"],
                "aiConnections": Data(connections.utf8),
                "aiDefaultModel": model("chat-1", on: chatConnection),
                "quickActionModel": model("action-1", on: Self.connection),
                "quickActionInstructions": ["summarize": "Summarize in one line."]
            ]
        }
    }
}
