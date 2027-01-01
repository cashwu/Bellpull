import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// The example numbers are the design's. E1 and E3 are checked by hand: XCUITest's events do not reach
    /// macOS's selection, which then stays up and takes the keyboard from whatever runs next.
    @MainActor
    @Suite("Ask AI About Screenshot")
    struct ScreenshotChatTests {
        private static let command = "Ask AI About Screenshot"

        @Test("E6: with a model that cannot see it says so, and only the command closes the palette")
        func aBlindModelIsExplained() async throws {
            let refusal = "This model can't read images. Switch model to attach one."
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                try desktop.launch(Self.command)
                try desktop.app.staticTexts[refusal].requireVisible()
                #expect(!desktop.search("ai").exists)
                try desktop.app.staticTexts[refusal].requireGone()

                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
                let field = desktop.search("ai")
                try field.requireText("")
                desktop.app.typeText("abc")
                try chooseScreenshot(in: desktop)
                try desktop.app.staticTexts[refusal].requireVisible()
                try field.requireText("abc")
            }
        }

        private func chooseScreenshot(in desktop: Desktop) throws {
            desktop.command("a", shift: true)
            let item = desktop.button(startingWith: "Screenshot…")
            try item.requireVisible()
            item.click()
        }

        /// OpenRouter, the one provider whose models do not all take images, but on this Mac; nothing
        /// listens on the discard port.
        private func preferences() -> [String: Any] {
            let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connections = """
                [{"id":"\(connection)","name":"Local","provider":"openRouter",\
                "baseURL":"http://127.0.0.1:9/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true, "aiDisabledRoutes": ["appleIntelligence"],
                "aiConnections": Data(connections.utf8), "aiDefaultModel": Data(model.utf8)
            ]
        }
    }
}
