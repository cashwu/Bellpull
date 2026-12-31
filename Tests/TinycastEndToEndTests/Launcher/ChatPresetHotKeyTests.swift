import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// A chat preset's hotkey and deep link. The example numbers are that design's. XCUITest types into
    /// the app itself, so the system-wide press is left to a manual check.
    @MainActor
    @Suite("Chat Preset Hotkeys")
    struct ChatPresetHotKeyTests {
        private static let comic = "6f1b0c52-6a0b-4b7e-9c55-0d5b8f0e7a11"
        private static let sketchPad = "9c4e3f85-9d3e-4ea1-8f88-3a8eb131ad44"

        @Test("E1: a preset takes a hotkey in the launcher and keeps it across a launch")
        func aPresetTakesAHotKey() async throws {
            try await EndToEnd.run(
                .expanded, saved: { _ in preferences() }, prepare: savePresets
            ) { desktop in
                let keycap = desktop.app.staticTexts["F18"]
                let recorder = desktop.app.descendants(matching: .any)["hotkey.recorder"]
                try desktop.find("html comic")
                try keycap.requireGone()
                try desktop.action("Add Hotkey")
                try recorder.requireVisible()
                desktop.key(.F18, [.control, .option, .shift])
                try recorder.requireGone()
                try keycap.requireVisible()
                try desktop.relaunch()
                try desktop.find("html comic")
                try keycap.requireVisible()
            }
        }

        @Test("E10, E11: a preset's link asks, opens nothing on Cancel, and never closes its own chat")
        func aLinkAsksAndAlwaysOpens() async throws {
            try await EndToEnd.run(
                .expanded, saved: { _ in preferences() }, prepare: savePresets
            ) { desktop in
                let app = desktop.app
                let once = app.buttons["Run Once"]
                let window = app.windows["New Chat"]
                let link = try #require(url(Self.comic))
                try await desktop.reopen(url: link)
                try once.requireVisible()
                desktop.key(.return)
                try once.requireGone()

                try await desktop.reopen(url: link)
                try once.requireVisible()
                // Checked this late, a window the cancelled link opened would be up by now.
                #expect(!window.exists)
                try once.clickWhenReady()
                try control("html comic", in: window).requireVisible()
                let composer = window.textViews["Message"]
                app.typeText("abc")
                try composer.requireText("abc")

                try await desktop.reopen(url: link)
                try app.buttons["Always Allow"].clickWhenReady()
                app.typeText("def")
                try composer.requireText("abcdef")
                // Nothing asks now, so the window is in front as the link arrives.
                try await desktop.reopen(url: link)
                app.typeText("ghi")
                try composer.requireText("abcdefghi")
                try control("html comic", in: window).requireVisible()
            }
        }

        @Test("E7: a preset called over Quick AI keeps the line typed into an empty chat, not a used one's")
        func quickAIKeepsAnUnsentLine() async throws {
            let server = try await ReplyServer.start(reply: "Yes")
            defer { server.stop() }
            let saved = preferences(port: server.port)
            try await EndToEnd.run(.expanded, saved: { _ in saved }, prepare: savePresets) { desktop in
                let app = desktop.app
                let quickAI = desktop.search("ai")
                let pill = control("Sketch Pad", in: app)
                let link = try #require(url(Self.sketchPad))
                try await desktop.reopen(url: link)
                try app.buttons["Always Allow"].clickWhenReady()
                try pill.requireVisible()
                try quickAI.requireText("")
                desktop.command("w")
                try quickAI.requireGone()

                // Quick AI's own command drops a preset nothing was sent with.
                try await desktop.reopen(url: URL(string: "tinycast-dev-e2e://command/ai-chat"))
                try quickAI.requireText("")
                try pill.requireGone()
                app.typeText("abc")
                try quickAI.requireText("abc")
                try await desktop.reopen(url: link)
                try pill.requireVisible()
                try quickAI.requireText("abc")

                let paste = desktop.button(startingWith: "Paste")
                desktop.key(.return)
                try paste.requireVisible()
                app.typeText("def")
                try quickAI.requireText("def")
                try await desktop.reopen(url: link)
                try quickAI.requireText("")
                try paste.requireGone()
                try pill.requireVisible()
            }
        }

        @Test("E12: a link says that AI is off, or that its preset is gone, and asks nothing")
        func aLinkThatCannotRunSaysWhy() async throws {
            let gone = try #require(url("00000000-0000-4000-8000-000000000000"))
            let comic = try #require(url(Self.comic))
            for (isOn, link, message) in [
                (false, comic, "“Chat Preset” is turned off"), (true, gone, "Bellpull can’t open this link")
            ] {
                try await EndToEnd.run(
                    .expanded, saved: { _ in preferences(isOn: isOn) }, prepare: savePresets
                ) { desktop in
                    try await desktop.reopen(url: link)
                    try desktop.app.staticTexts[message].requireVisible()
                    #expect(!desktop.app.buttons["Run Once"].exists)
                    #expect(!desktop.app.windows["New Chat"].exists)
                }
            }
        }

        // MARK: Setup

        private func url(_ preset: String) -> URL? { URL(string: "tinycast-dev-e2e://chat-preset/\(preset)") }

        /// The only provider is on this Mac; nothing listens on the default port, the discard one.
        private func preferences(isOn: Bool = true, port: UInt16 = 9) -> [String: Any] {
            let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connections = """
                [{"id":"\(connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": isOn, "aiDisabledRoutes": ["appleIntelligence"],
                "aiConnections": Data(connections.utf8), "aiDefaultModel": Data(model.utf8)
            ]
        }

        private func savePresets(_ support: URL) throws {
            let presets = [
                (Self.comic, "html comic", ""), (Self.sketchPad, "Sketch Pad", #","opensIn":"quickAI""#)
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
    }
}
