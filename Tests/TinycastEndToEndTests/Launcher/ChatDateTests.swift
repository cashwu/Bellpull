import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    /// What a real send tells the model about today. The example numbers are the design's.
    @MainActor
    @Suite("Chat Date")
    struct ChatDateTests {
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
        private static let preset = "7d2a1c74-8c2d-4d90-9e77-2f7da0209c22"

        @Test("E7: a question carries today's date to an API model")
        func aQuestionCarriesToday() async throws {
            let before = Self.today()
            let sent = try await instructions(asking: "alpha", systemPromptEnabled: true)
            // Either day will do when midnight passes while the app is open.
            #expect(
                sent.contains { $0.contains(before) || $0.contains(Self.today()) },
                "the question went out without \(before)")
        }

        @Test("E8: with the system prompt off a question carries no date")
        func theSwitchWithholdsToday() async throws {
            let sent = try await instructions(asking: "alpha", systemPromptEnabled: false)
            #expect(!sent.isEmpty)
            #expect(!sent.contains { $0.contains("Today is") })
        }

        @Test("E9: a preset's chat carries today's date ahead of the preset's own text")
        func aPresetsQuestionCarriesToday() async throws {
            let before = Self.today()
            let sent = try await instructions(
                asking: "alpha", systemPromptEnabled: true, fromPreset: true)
            #expect(
                sent.contains {
                    $0.hasSuffix(before + "\n\nReview for SEO.")
                        || $0.hasSuffix(Self.today() + "\n\nReview for SEO.")
                }, "the preset's question went out without \(before)")
        }

        private func instructions(
            asking question: String, systemPromptEnabled: Bool, fromPreset: Bool = false
        ) async throws -> [String] {
            let server = try await ReplyServer.start(reply: "Yes")
            defer { server.stop() }
            let saved = preferences(port: server.port, systemPromptEnabled: systemPromptEnabled)
            try await EndToEnd.run(.expanded, saved: { _ in saved }, prepare: savePreset) { desktop in
                let field = desktop.search("ai")
                if fromPreset {
                    desktop.app.typeText("qd")
                    try desktop.app.staticTexts["Reviewer"].requireVisible()
                    desktop.key(.return)
                } else {
                    desktop.key(.tab)
                }
                try field.requireText("")
                desktop.app.typeText(question)
                desktop.key(.return)
                try desktop.button(startingWith: "Paste").requireVisible()
            }
            return server.instructions(asking: question)
        }

        private func savePreset(_ support: URL) throws {
            let preset = """
                [{"id":"\(Self.preset)","name":"Reviewer","instructions":"Review for SEO.",\
                "toolScope":{"isEnabled":true,"excluded":[]},"createdAt":0,"opensIn":"quickAI"}]
                """
            try Data(preset.utf8).write(to: support.appending(path: "chat-presets.json"))
        }

        private static func today() -> String {
            let day = DateFormatter()
            day.locale = Locale(identifier: "en_US_POSIX")
            day.dateFormat = "EEEE, yyyy-MM-dd"
            return "Today is \(day.string(from: Date())) (\(TimeZone.current.identifier))."
        }

        private func preferences(port: UInt16, systemPromptEnabled: Bool) -> [String: Any] {
            let connection = """
                [{"id":"\(Self.connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(Self.connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"], "aiConnections": Data(connection.utf8),
                "aiDefaultModel": Data(model.utf8), "aiSystemPromptEnabled": systemPromptEnabled,
                "launcherAliases": ["chat-preset:\(Self.preset)": "qd"]
            ]
        }
    }
}
