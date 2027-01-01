import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Text selected in a note, asked about in Quick AI. The example numbers are the design's.
    @MainActor
    @Suite("Ask AI About Selection")
    struct SelectionChatTests {
        private static let command = "Ask AI About Selection"
        private static let original = "The sky is blue."

        @Test("E1, E11: the selection waits in Quick AI, and only Return sends it with the question")
        func aSelectionIsAskedAbout() async throws {
            let server = try await ReplyServer.start(reply: "Blue sky")
            defer { server.stop() }
            let saved = preferences(port: server.port)
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await openLauncher(over: Self.original, selecting: true, in: desktop)
                try desktop.launch(Self.command)
                let field = desktop.search("ai")
                try field.requireText("")
                try control("Attached \(Self.original)", in: desktop.app).requireVisible()
                desktop.app.typeText("why")
                try field.requireText("why")
                #expect(!server.asked(Self.original))

                desktop.key(.return)
                try field.requireText("")
                // An app's name here would mean the note lost its place as where a paste goes.
                try desktop.button(startingWith: "Paste").requireVisible()
                #expect(!desktop.button(startingWith: "Paste to").exists)
                // The attachment goes out inside the question, so the request is found by both.
                let question = "Attached selected text: \(Self.original)\n```\n\(Self.original)\n```\n\nwhy"
                #expect(server.turns(asking: question).map(\.texts) == [[question]])
            }
        }

        /// By a link: XCUITest types into the app itself, so it cannot press a system-wide shortcut.
        @Test("E7: run over an empty Quick AI chat, it attaches the selection and keeps the typed line")
        func anUnsentLineIsKept() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                try await openLauncher(over: Self.original, selecting: true, in: desktop)
                try desktop.search().requireText("")
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
                let field = desktop.search("ai")
                try field.requireText("")
                desktop.app.typeText("abc")
                try field.requireText("abc")
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ask-about-selection"))
                try control("Attached \(Self.original)", in: desktop.app).requireVisible()
                try field.requireText("abc")
            }
        }

        @Test("E2: with nothing selected it says so and opens no chat")
        func nothingSelectedIsExplained() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                try await openLauncher(over: Self.original, selecting: false, in: desktop)
                try desktop.launch(Self.command)
                try desktop.app.staticTexts["Select some text first."].requireVisible()
                #expect(!desktop.search("ai").exists)
                try desktop.note.requireText(Self.original)
            }
        }

        @Test("E11: with AI off the launcher has neither command that asks about something")
        func withoutAIThereIsNoCommand() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences(aiEnabled: false) }) { desktop in
                try desktop.search().requireText("")
                desktop.app.typeText(Self.command)
                try desktop.search().requireText(Self.command)
                try desktop.app.staticTexts[Self.command].requireGone()
                desktop.command("a")
                desktop.app.typeText("Ask AI About Screenshot")
                try desktop.search().requireText("Ask AI About Screenshot")
                try desktop.app.staticTexts["Ask AI About Screenshot"].requireGone()
            }
        }

        private func openLauncher(over text: String, selecting: Bool, in desktop: Desktop) async throws {
            try desktop.launch("Create Note")
            try desktop.note.requireText("")
            desktop.app.typeText(text)
            try desktop.note.requireText(text)
            if selecting { desktop.command("a") }
            try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://search"))
        }

        /// The only provider is on this Mac; nothing listens on the default port, the discard one.
        private func preferences(port: UInt16 = 9, aiEnabled: Bool = true) -> [String: Any] {
            let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connections = """
                [{"id":"\(connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": aiEnabled, "notesEnabled": true,
                // Always Allow, as the app saves it, so the link asks nothing.
                "allowedDeepLinks": ["command%3Aask-about-selection"],
                "quickActionsEnabled": false, "aiDisabledRoutes": ["appleIntelligence"],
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
