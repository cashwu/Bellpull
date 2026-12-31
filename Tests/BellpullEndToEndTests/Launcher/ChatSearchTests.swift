import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Finding a chat by what was said in it. The example numbers are the design's.
    @MainActor
    @Suite("Chat Search")
    struct ChatSearchTests {
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
        private static let filler = String(repeating: "filler words ", count: 60) + "end"

        @Test("E14: the window opens a chat found by its words at those words, and drops them with the chat")
        func theWindowOpensAChatAtTheMatch() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                try await desktop.reopen(url: URL(string: "tinycast-dev-e2e://command/ai-chat-window"))
                let composer = app.textViews["Message"]
                try composer.requireText("")
                for line in ["alpha", "the comet is near", Self.filler, Self.filler] {
                    app.typeText(line)
                    desktop.key(.return)
                    try composer.requireText("")
                    try control("Stop Response", in: app).requireGone()
                }
                desktop.command("n")
                app.typeText("beta")
                desktop.key(.return)
                try composer.requireText("")
                try control("Stop Response", in: app).requireGone()

                let list = app.outlines.firstMatch
                let filter = app.textFields.matching(
                    NSPredicate(format: "placeholderValue == %@", "Search")
                ).firstMatch
                try filter.clickWhenReady()
                app.typeText("comet")
                try list.staticTexts["beta"].requireGone()
                try list.staticTexts["the comet is near"].clickWhenReady()
                let find = app.searchFields.firstMatch
                try find.requireText("comet")
                // Right of the sidebar, whose snippet says the same.
                try requireShown("the comet is near", rightOf: list, in: app)

                desktop.key(.tab, .control)
                try find.requireText("")
            }
        }

        @Test("E15: Chat History lists the chat with its words, and says so when nothing holds them")
        func chatHistoryShowsTheMatch() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }) { desktop in
                let app = desktop.app
                desktop.key(.tab)
                try desktop.search("ai").requireText("")
                // Many short questions: the launcher takes long ones too slowly to type them here.
                let later = (1...5).map { "more \($0)" }
                for line in ["alpha", "the comet is near"] + later {
                    app.typeText(line)
                    desktop.key(.return)
                    try desktop.search("ai").requireText("")
                    try control("Stop", in: app).requireGone()
                }
                desktop.command("y")
                let field = desktop.search("aiHistory")
                try field.requireText("")
                app.typeText("comet")
                try requireListedAndPreviewed("the comet is near", below: field, in: app)
                app.typeText("zz")
                try control("No matching chats", in: app).requireVisible()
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

        /// On screen, not only in the transcript: what is scrolled away exists as well.
        private func requireShown(
            _ message: String, rightOf other: XCUIElement, in app: XCUIElement,
            sourceLocation: SourceLocation = #_sourceLocation
        ) throws {
            let edge = other.frame.maxX
            let deadline = Date(timeIntervalSinceNow: 4)
            var isShown = false
            while !isShown, Date() < deadline {
                isShown = app.staticTexts.matching(NSPredicate(format: "value == %@", message))
                    .allElementsBoundByIndex.contains { $0.frame.minX > edge && $0.isHittable }
            }
            try #require(isShown, sourceLocation: sourceLocation)
        }

        /// Under the title in the list, and beside it in the preview, scrolled to where it is on screen.
        /// By frame: the palette never activates the app, and either copy may come first.
        private func requireListedAndPreviewed(
            _ message: String, below field: XCUIElement, in app: XCUIElement,
            sourceLocation: SourceLocation = #_sourceLocation
        ) throws {
            let copies = app.staticTexts.matching(NSPredicate(format: "value == %@", message))
            let top = field.frame.maxY
            let deadline = Date(timeIntervalSinceNow: 4)
            var frames: [CGRect] = []
            var isShown = false
            while !isShown, Date() < deadline {
                frames = copies.allElementsBoundByIndex.map(\.frame).sorted { $0.minX < $1.minX }
                isShown =
                    frames.count == 2 && frames[1].minX > frames[0].maxX
                    && frames.allSatisfy { $0.minY > top }
            }
            try #require(isShown, "\(frames), field ends at \(top)", sourceLocation: sourceLocation)
        }

        private func control(_ title: String, in app: XCUIElement) -> XCUIElement {
            app.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }
    }
}
