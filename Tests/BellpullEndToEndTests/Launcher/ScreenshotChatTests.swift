import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Part of the screen, asked about in Quick AI. The example numbers are the design's.
    @MainActor
    @Suite("Ask AI About Screenshot")
    struct ScreenshotChatTests {
        private static let command = "Ask AI About Screenshot"
        private static let attached = "Attached Image"

        @Test(
            "E1: the picked region waits in Quick AI, and only Return sends it with the question",
            .enabled(if: EndToEnd.testScreenCapture, "Bellpull Dev E2E needs Screen Recording permission."))
        func aRegionIsAskedAbout() async throws {
            let server = try await ReplyServer.start(reply: "A desktop")
            defer { server.stop() }
            try await EndToEnd.run(.expanded, saved: { _ in preferences(port: server.port) }) { desktop in
                try desktop.launch(Self.command)
                try desktop.search().requireGone()
                try await pickRegion()
                try control(Self.attached, in: desktop.app).requireVisible()
                let field = desktop.search("ai")
                try field.requireText("")
                desktop.app.typeText("what")
                try field.requireText("what")
                #expect(!server.asked("what"))
                desktop.key(.return)
                try control("A desktop", in: desktop.app).requireVisible()
                #expect(server.images(asking: "what").first?.first?.count == 1)
            }
        }

        @Test(
            "E3: from Quick AI's menu the typed line is there afterwards, with a picture or without",
            .enabled(if: EndToEnd.testScreenCapture, "Bellpull Dev E2E needs Screen Recording permission."))
        func quickAIComesBack() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
                let field = desktop.search("ai")
                try field.requireText("")
                desktop.app.typeText("abc")
                try chooseScreenshot(in: desktop)
                try field.requireGone()
                try await Task.sleep(for: .seconds(1))
                desktop.key(.escape)
                try field.requireText("abc")
                #expect(!control(Self.attached, in: desktop.app).exists)

                try chooseScreenshot(in: desktop)
                try field.requireGone()
                try await pickRegion()
                try control(Self.attached, in: desktop.app).requireVisible()
                try field.requireText("abc")
            }
        }

        @Test("E6: with a model that cannot see it says so, and only the command closes the palette")
        func aBlindModelIsExplained() async throws {
            let refusal = "This model can't read images. Switch model to attach one."
            try await EndToEnd.run(.expanded, saved: { _ in preferences(readsImages: false) }) { desktop in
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

        /// Dragged over whatever is on screen; macOS's selection takes a moment to come up.
        private func pickRegion() async throws {
            try await Task.sleep(for: .seconds(1))
            let screen = XCUIApplication(bundleIdentifier: "com.apple.finder").menuBars.firstMatch
                .coordinate(withNormalizedOffset: .zero)
            screen.withOffset(CGVector(dx: 200, dy: 200)).press(
                forDuration: 0.2, thenDragTo: screen.withOffset(CGVector(dx: 500, dy: 400)))
        }

        /// OpenRouter, the one provider whose models do not all take images, but on this Mac; nothing listens on the default port, the discard one.
        private func preferences(port: UInt16 = 9, readsImages: Bool = true) -> [String: Any] {
            let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connections = """
                [{"id":"\(connection)","name":"Local","provider":"openRouter",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],\
                "visionModels":[\(readsImages ? "\"plain-1\"" : "")]}]
                """
            let model = #"{"api":{"connection":"\#(connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true, "aiDisabledRoutes": ["appleIntelligence"],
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
