import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Calling a chat preset from the launcher. The example numbers are the design's.
    @MainActor
    @Suite("Chat Presets")
    struct ChatPresetTests {
        private static let comic = "6f1b0c52-6a0b-4b7e-9c55-0d5b8f0e7a11"
        private static let reviewer = "7a2c1d63-7b1c-4c8f-8d66-1e6c9f1f8b22"
        private static let sketchPad = "9c4e3f85-9d3e-4ea1-8f88-3a8eb131ad44"
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"

        @Test("E1, E7: a preset opens an empty chat ready to type into, wherever focus was")
        func aPresetOpensAChatReadyToTypeInto() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }, prepare: savePresets) { desktop in
                let app = desktop.app
                desktop.app.typeText("comic")
                try app.staticTexts["html comic"].requireVisible()
                desktop.key(.return)
                try desktop.search().requireGone()
                let window = app.windows["New Chat"]
                try window.requireVisible()
                try control("html comic", in: window).requireVisible()
                try control("sketch-1", in: window).requireVisible()
                let composer = window.textViews["Message"]
                try composer.requireText("")
                app.typeText("abc")
                try composer.requireText("abc")

                let sidebar = window.textFields.firstMatch
                sidebar.click()
                app.typeText("zz")
                try sidebar.requireText("zz")
                try composer.requireText("abc")

                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://search"))
                try desktop.search().requireText("")
                app.typeText("rev")
                try app.staticTexts["Reviewer"].requireVisible()
                desktop.key(.return)
                try desktop.search().requireGone()
                try control("Reviewer", in: window).requireVisible()
                // No model of its own, so the default.
                try control("plain-1", in: window).requireVisible()
                app.typeText("def")
                try composer.requireText("abcdef")
                try sidebar.requireText("zz")
            }
        }

        @Test("E2: a preset leaves the launcher while AI is off and comes back with its alias")
        func aPresetIsListedOnlyWhileAIIsOn() async throws {
            try await EndToEnd.run(
                .expanded,
                saved: { home in
                    preferences.merging(["folderSyncFolder": SyncedMac.folder(in: home).path]) { $1 }
                },
                prepare: { support in
                    try SyncedMac.makeFolder(support)
                    try savePresets(support)
                }
            ) { desktop in
                let other = SyncedMac(home: desktop.home)
                let preset = desktop.app.staticTexts["html comic"]
                desktop.app.typeText("comic")
                try preset.requireVisible()
                try await other.waitUntilJoined()
                try other.set("ai.enabled", to: false)
                try preset.requireGone()
                try desktop.search().requireText("comic")
                try other.set("ai.enabled", to: true)
                try preset.requireVisible()
            }
        }

        @Test("E10, E11, E12: a preset opens in Quick AI, moves to the window, and unused is gone next time")
        func aPresetOpensInQuickAI() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences }, prepare: savePresets) { desktop in
                let app = desktop.app
                let quickAI = desktop.search("ai")
                let pill = control("Sketch Pad", in: app)
                app.typeText("qd")
                try app.staticTexts["Sketch Pad"].requireVisible()
                desktop.key(.return)
                try quickAI.requireText("")
                try pill.requireVisible()
                try control("sketch-1", in: app).requireVisible()

                desktop.key(.escape)
                try desktop.search().requireVisible()
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
                try quickAI.requireText("")
                try control("plain-1", in: app).requireVisible()
                try pill.requireGone()

                desktop.key(.escape)
                try desktop.search().requireVisible()
                desktop.key(.escape)
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://search"))
                try desktop.search().requireText("")
                app.typeText("qd")
                try app.staticTexts["Sketch Pad"].requireVisible()
                desktop.key(.return)
                try quickAI.requireText("")
                app.typeText("abc")
                try quickAI.requireText("abc")
                desktop.command("j")
                try quickAI.requireGone()
                let window = app.windows["New Chat"]
                try control("Sketch Pad", in: window).requireVisible()
                try control("sketch-1", in: window).requireVisible()
                let composer = window.textViews["Message"]
                try composer.requireText("abc")
                app.typeText("def")
                try composer.requireText("abcdef")

                // The window is open on an empty chat, which stays, so nothing but ⌘J moves focus back.
                let sidebar = window.textFields.firstMatch
                sidebar.click()
                app.typeText("zz")
                try sidebar.requireText("zz")
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
                try quickAI.requireText("")
                app.typeText("ghi")
                try quickAI.requireText("ghi")
                desktop.command("j")
                try quickAI.requireGone()
                try composer.requireText("abcdef\nghi")
                app.typeText("jkl")
                try composer.requireText("abcdef\nghijkl")
                try sidebar.requireText("zz")
                try control("Sketch Pad", in: window).requireVisible()
            }
        }

        // MARK: Setup

        /// The only provider is an address on this Mac where nothing listens, and nothing is sent.
        private var preferences: [String: Any] {
            let connection = """
                [{"id":"\(Self.connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:9/v1","models":["plain-1","sketch-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(Self.connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"], "aiConnections": Data(connection.utf8),
                "aiDefaultModel": Data(model.utf8),
                "launcherAliases": [
                    "chat-preset:\(Self.comic)": "comic", "chat-preset:\(Self.reviewer)": "rev",
                    "chat-preset:\(Self.sketchPad)": "qd"
                ]
            ]
        }

        private func savePresets(_ support: URL) throws {
            let model = #","model":{"api":{"connection":"\#(Self.connection)","model":"sketch-1"}}"#
            let presets = [
                (Self.comic, "html comic", model), (Self.reviewer, "Reviewer", ""),
                (Self.sketchPad, "Sketch Pad", model + #","opensIn":"quickAI""#)
            ].map {
                """
                {"id":"\($0)","name":"\($1)","instructions":"Help.",\
                "toolScope":{"isEnabled":true,"excluded":[]},"createdAt":0\($2)}
                """
            }
            try Data("[\(presets.joined(separator: ","))]".utf8)
                .write(to: support.appending(path: "chat-presets.json"))
        }

        private func control(_ title: String, in window: XCUIElement) -> XCUIElement {
            window.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }

        private func waitFor(
            _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
        ) async throws {
            let deadline = ContinuousClock.now + .seconds(5)
            while !condition(), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
            }
            try #require(condition(), sourceLocation: sourceLocation)
        }
    }
}
