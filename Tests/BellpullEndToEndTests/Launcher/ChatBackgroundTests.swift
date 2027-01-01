import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Background chat replies")
    struct ChatBackgroundTests {
        enum WindowState: CaseIterable { case open, closed, minimized }

        @Test("E1, E3: only closed or minimized windows show completion", arguments: WindowState.allCases)
        func completionHUD(state: WindowState) async throws {
            let server = try await ReplyServer.start(reply: "Ready now")
            defer { server.stop() }
            server.holdReplies()
            let saved = preferences(port: server.port)
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                let app = desktop.app
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat-window"))
                let composer = app.textViews["Message"]
                try composer.requireText("")
                app.typeText("alpha")
                desktop.key(.return)
                let stop = app.buttons["Stop Response"].firstMatch
                try stop.requireVisible()
                switch state {
                case .open: break
                case .minimized:
                    try app.windows["AIChatWindow"].buttons[XCUIIdentifierMinimizeWindow].clickWhenReady()
                    try #require(composer.wait(for: \.isHittable, toEqual: false, timeout: 3))
                case .closed:
                    desktop.key(.escape)
                    try composer.requireGone()
                }
                server.releaseReplies()
                let hud = app.staticTexts.matching(
                    NSPredicate(format: "value == %@", "AI response complete")
                ).firstMatch
                if state != .open {
                    try hud.requireVisible()
                    try hud.requireGone()
                } else {
                    try app.scrollViews.staticTexts.matching(
                        NSPredicate(format: "value == %@", "Ready now")
                    ).firstMatch.requireVisible()
                    try stop.requireGone()
                    #expect(!hud.waitForExistence(timeout: 1))
                }
            }
        }

        private func preferences(port: UInt16) -> [String: Any] {
            let id = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connection = """
                [{"id":"\(id)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(id)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"], "aiConnections": Data(connection.utf8),
                "aiDefaultModel": Data(model.utf8)
            ]
        }
    }
}
