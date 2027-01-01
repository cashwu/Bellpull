import Foundation
import Testing

@testable import Bellpull

extension AISuite {
    /// What ↵ does with Quick AI's reply. The example numbers are those of Paste Last Response's design.
    @MainActor
    @Suite("Quick AI Default Action")
    struct QuickAIDefaultActionTests {
        private typealias Chat = AIChatTests

        private static func answered(_ scratch: Chat.ChatScratch) async -> AIChatState {
            let chat = AIChatState(history: scratch.store)
            chat.send("Ask A", using: Chat.ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
            await Chat.settled(chat)
            return chat
        }

        // MARK: What ↵ does

        @Test("E11: ↵ runs the chosen action over a finished reply", arguments: QuickAIDefaultAction.allCases)
        func returnRunsTheChosenAction(_ action: QuickAIDefaultAction) async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            #expect(chat.returnAction(for: " ", defaultAction: action) == .perform(action))
        }

        @Test("E11: typed text, a file and an edit are still sent", arguments: QuickAIDefaultAction.allCases)
        func returnStillSends(_ action: QuickAIDefaultAction) async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            #expect(chat.returnAction(for: "Ask B", defaultAction: action) == .send)
            let question = try #require(chat.session.lastQuestion)
            try #require(chat.beginEditing(question.id, settingAside: "") != nil)
            #expect(chat.returnAction(for: "", defaultAction: action) == .send)
            _ = chat.endEditing()
            chat.attach(Chat.image(1))
            #expect(chat.returnAction(for: "", defaultAction: action) == .send)
        }

        @Test("E11: a reply still arriving is stopped, and one that failed is left alone", arguments: QuickAIDefaultAction.allCases)
        func returnStopsAndSkipsAFailure(_ action: QuickAIDefaultAction) async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            let stalled = Chat.StalledProvider()
            chat.send("Ask B", using: stalled)
            #expect(chat.returnAction(for: "", defaultAction: action) == .stop)
            chat.cancel()
            stalled.finishAll()
            #expect(chat.returnAction(for: "", defaultAction: action) == .send)
        }

        // MARK: The ⌘K menu

        @Test(
            "E12: the action ↵ runs shows ↵, and pasting always shows its own chord",
            arguments: [
                (AIChatState.ReturnAction.perform(.paste), ["⌘↵", "⇧⌘C", "⌘J"]),
                (.perform(.copy), ["⌘↵", "↵", "⌘J"]),
                (.perform(.continueInChat), ["⌘↵", "⇧⌘C", "↵"]),
                (.send, ["⌘↵", "⇧⌘C", "⌘J"]),
                (.stop, ["⌘↵", "⇧⌘C", "⌘J"])
            ])
        func keycaps(_ onReturn: AIChatState.ReturnAction, _ expected: [String]) {
            let actions: [QuickAIDefaultAction] = [.paste, .copy, .continueInChat]
            #expect(actions.map(onReturn.keycap(of:)) == expected)
        }

        // MARK: The setting

        @Test("E16: ↵ pastes until the user chooses, and the choice is kept")
        func stored() throws {
            let preferences = try ScratchDefaults("quick-ai-action")
            func relaunched() -> AppSettings {
                AppSettings(defaults: preferences.defaults, domain: preferences.name)
            }
            let settings = relaunched()
            #expect(settings.quickAIDefaultAction == .paste)
            settings.quickAIDefaultAction = .copy
            #expect(relaunched().quickAIDefaultAction == .copy)
            preferences.defaults.set("future", forKey: "quickAIDefaultAction")
            #expect(relaunched().quickAIDefaultAction == .paste)
        }

        @Test("E17: a backup carries the choice, and one without it or with an unknown one changes nothing")
        func backup() throws {
            let source = try ScratchDefaults("quick-ai-action")
            let settings = AppSettings(defaults: source.defaults, domain: source.name)
            settings.quickAIDefaultAction = .copy
            var exported = SettingsBackup()
            exported.settings = SettingsBackup.settingsData(from: settings)
            let data = try JSONEncoder().encode(exported)

            let destination = try ScratchDefaults("quick-ai-action-import")
            let other = AppSettings(defaults: destination.defaults, domain: destination.name)
            func restore(_ data: Data) throws {
                let backup = try JSONDecoder().decode(SettingsBackup.self, from: data)
                _ = backup.applySettings(try #require(backup.settings), to: other)
            }
            try restore(data)
            #expect(other.quickAIDefaultAction == .copy)

            var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            for value in [nil, "future"] as [String?] {
                var fields = try #require(json["settings"] as? [String: Any])
                fields["quickAIDefaultAction"] = value
                json["settings"] = fields
                try restore(JSONSerialization.data(withJSONObject: json))
                #expect(other.quickAIDefaultAction == .copy)
            }
        }

        @Test("E18: the choice reaches the other Macs")
        func folderSync() async throws {
            let macs = try await ThreeMacs.joined(syncsSettings: true)
            macs.at(10)
            macs.a.settings.quickAIDefaultAction = .continueInChat
            try await macs.settle()
            for mac in [macs.b, macs.c] {
                #expect(mac.settings.quickAIDefaultAction == .continueInChat)
            }
        }
    }
}
