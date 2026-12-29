import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Editing a sent question from the keyboard. The example numbers are the design's.
    @MainActor
    @Suite("Chat Edits")
    struct ChatEditTests {
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"

        @Test("E17: Quick AI edits its last question, and Escape leaves the chat and the screen alone")
        func quickAIEditsItsLastQuestion() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                let field = desktop.search("ai")
                desktop.key(.tab)
                try field.requireText("")
                app.typeText("alpha")
                desktop.key(.return)
                try text("alpha", in: app).requireVisible()
                try field.requireText("")
                try control("Stop", in: app).requireGone()

                desktop.command("e")
                try field.requireText("alpha")
                try control("Editing Message", in: app).requireVisible()
                app.typeText(" beta")
                try field.requireText("alpha beta")
                desktop.key(.escape)
                try field.requireText("")
                try control("Editing Message", in: app).requireGone()
                try text("alpha", in: app).requireVisible()

                desktop.key(.upArrow)
                try field.requireText("alpha")
                desktop.command("a")
                desktop.key(.delete)
                try field.requireText("")
                try control("Editing Message", in: app).requireVisible()
                desktop.key(.delete)
                try control("Editing Message", in: app).requireGone()
                try text("alpha", in: app).requireVisible()

                app.typeText("draft")
                desktop.command("e")
                try field.requireText("alpha")
                app.typeText(" gamma")
                desktop.key(.return)
                try text("alpha gamma", in: app).requireVisible()
                try text("alpha", in: app).requireGone()
                try field.requireText("draft")
                try control("Editing Message", in: app).requireGone()
            }
        }

        @Test("E18: summoned again while its screen is still kept, Quick AI shows the chat as it was sent")
        func summoningQuickAIAgainEndsTheEdit() async throws {
            let kept = preferences.merging(["popToRootTimeout": 30]) { $1 }
            try await EndToEnd.run(.expanded, saved: { _ in kept }) { desktop in
                let app = desktop.app
                let field = desktop.search("ai")
                let quickAI = URL(string: "tinycast-dev-e2e://command/ai-chat")
                desktop.key(.tab)
                try field.requireText("")
                app.typeText("alpha")
                desktop.key(.return)
                try text("alpha", in: app).requireVisible()
                try control("Stop", in: app).requireGone()
                desktop.command("e")
                try field.requireText("alpha")
                app.typeText(" beta")
                try field.requireText("alpha beta")

                try await desktop.reopen(url: quickAI)
                try field.requireGone()
                try await desktop.reopen(url: quickAI)
                try field.requireText("")
                try control("Editing Message", in: app).requireGone()
                try text("alpha", in: app).requireVisible()
            }
        }

        @Test("E17: the window edits its last question, and Escape cancels before it closes")
        func theWindowEditsItsLastQuestion() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                try await desktop.reopen(url: URL(string: "tinycast-dev-e2e://command/ai-chat-window"))
                let composer = app.textViews["Message"]
                try composer.requireText("")
                app.typeText("alpha")
                desktop.key(.return)
                try text("alpha", in: app).requireVisible()
                try composer.requireText("")
                try control("Stop Response", in: app).requireGone()

                app.typeText("draft")
                desktop.command("e")
                try composer.requireText("alpha")
                app.typeText(" beta")
                try composer.requireText("alpha beta")
                desktop.key(.escape)
                try composer.requireText("draft")
                try text("alpha", in: app).requireVisible()

                desktop.command("a")
                desktop.key(.delete)
                try composer.requireText("")
                desktop.key(.upArrow)
                try composer.requireText("alpha")
                desktop.key(.escape)
                try composer.requireText("")
                app.typeText("draft")
                desktop.command("e")
                try composer.requireText("alpha")
                app.typeText(" gamma")
                desktop.key(.return)
                try text("alpha gamma", in: app).requireVisible()
                try text("alpha", in: app).requireGone()
                try composer.requireText("draft")
            }
        }

        // MARK: Setup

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

        /// A message of the transcript: the sidebar and the title bar show the same words.
        private func text(_ message: String, in app: XCUIElement) -> XCUIElement {
            app.scrollViews.staticTexts.matching(NSPredicate(format: "value == %@", message)).firstMatch
        }

        private func control(_ title: String, in app: XCUIElement) -> XCUIElement {
            app.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }
    }
}
