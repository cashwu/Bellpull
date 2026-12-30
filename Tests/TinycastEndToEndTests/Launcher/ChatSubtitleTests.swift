import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Subtitle files sent through the service Finder's menu uses; the menu itself is left to a manual
    /// check. The example numbers are that design's.
    @MainActor
    @Suite("Subtitles from Finder")
    struct ChatSubtitleTests {
        private static let preset = "6f1b0c52-6a0b-4b7e-9c55-0d5b8f0e7a11"
        private static let subtitles =
            "1\n00:00:01,000 --> 00:00:02,000\nHello there\n\n2\n00:00:02,000 --> 00:00:03,000\nGoodbye\n"

        @Test("E1, E7: the chosen preset's chat takes the file, waits for Return, and sends only speech")
        func theChosenPresetSendsOnlySpeech() async throws {
            let server = try await ReplyServer.start(reply: "Yes")
            defer { server.stop() }
            let saved = preferences(port: server.port, preset: Self.preset)
            try await EndToEnd.run(.expanded, saved: { _ in saved }, prepare: savePreset) { desktop in
                let window = desktop.app.windows["New Chat"]
                let pasteboard = try send("talk.srt", from: desktop.home)
                defer { pasteboard.releaseGlobally() }
                try control("Video Summary", in: window).requireVisible()
                try control("Attached talk.srt", in: window).requireVisible()
                #expect(!server.asked("Hello there"))
                desktop.app.typeText("Summarize")
                try window.textViews["Message"].requireText("Summarize")
                desktop.key(.return)
                try control("Yes", in: desktop.app).requireVisible()
                let sent = "Attached file: talk.srt\n```srt\nHello there\nGoodbye\n```\n\nSummarize"
                #expect(server.turns(asking: sent).map(\.texts) == [[sent]])
                #expect(server.instructions(asking: sent).first?.contains("Sum it up.") == true)
            }
        }

        @Test("E8: with no preset chosen, a plain chat takes the file")
        func aPlainChatTakesTheFile() async throws {
            let saved = preferences()
            try await EndToEnd.run(.expanded, saved: { _ in saved }, prepare: savePreset) { desktop in
                let window = desktop.app.windows["New Chat"]
                let pasteboard = try send("talk.srt", from: desktop.home)
                defer { pasteboard.releaseGlobally() }
                try control("Attached talk.srt", in: window).requireVisible()
                #expect(!control("Video Summary", in: window).exists)
            }
        }

        @Test("E10: with AI off it says so and opens nothing")
        func aiOffOpensNothing() async throws {
            let saved = preferences(isOn: false, preset: Self.preset)
            try await EndToEnd.run(.expanded, saved: { _ in saved }, prepare: savePreset) { desktop in
                let pasteboard = try send("talk.srt", from: desktop.home)
                defer { pasteboard.releaseGlobally() }
                try desktop.app.staticTexts["Tinycast AI is off"].requireVisible()
                #expect(!desktop.app.windows["New Chat"].exists)
            }
        }

        // MARK: Setup

        /// The service returns before the app reads the pasteboard, so the caller releases it at the end.
        private func send(
            _ name: String, from home: URL, sourceLocation: SourceLocation = #_sourceLocation
        ) throws -> NSPasteboard {
            let file = home.appending(path: name)
            try Data(Self.subtitles.utf8).write(to: file)
            let pasteboard = NSPasteboard.withUniqueName()
            pasteboard.writeObjects([file as NSURL])
            try #require(
                NSPerformService("Send to Tinycast Dev E2E", pasteboard), "macOS did not run the service",
                sourceLocation: sourceLocation)
            return pasteboard
        }

        /// The only provider is on this Mac; nothing listens on the default port, the discard one.
        private func preferences(isOn: Bool = true, port: UInt16 = 9, preset: String? = nil) -> [String: Any] {
            let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connections = """
                [{"id":"\(connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(connection)","model":"plain-1"}}"#
            var saved: [String: Any] = [
                "AppleLanguages": ["en"], "aiEnabled": isOn, "aiDisabledRoutes": ["appleIntelligence"],
                "aiConnections": Data(connections.utf8), "aiDefaultModel": Data(model.utf8)
            ]
            saved["aiSubtitlePreset"] = preset
            return saved
        }

        private func savePreset(_ support: URL) throws {
            let preset = """
                [{"id":"\(Self.preset)","name":"Video Summary","instructions":"Sum it up.",\
                "toolScope":{"isEnabled":true,"excluded":[]},"createdAt":0}]
                """
            try Data(preset.utf8).write(to: support.appending(path: "chat-presets.json"))
        }

        private func control(_ title: String, in element: XCUIElement) -> XCUIElement {
            element.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }
    }
}
