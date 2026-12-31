import AppKit
import Carbon.HIToolbox
import Testing

@testable import Bellpull

extension QuickActionsSuite {
    /// A result carried into chat. The example numbers are the design's.
    @MainActor
    @Suite("Follow-Up")
    struct QuickActionFollowUpTests {
        private typealias Chat = AISuite.AIChatTests

        @Test("E1: the question names the action and keeps the original text as it was")
        func theQuestionCarriesTheOriginal() {
            let question = QuickActionFollowUp.question(for: .summarize, selection: "The sky is blue.")
            #expect(
                question == "\(BuiltInQuickAction.summarize.title)\n\n"
                    + String(localized: "Original text:", bundle: .bellpull) + "\nThe sky is blue.")
            let spaced = "  First\n\n\tSecond \n"
            #expect(QuickActionFollowUp.question(for: .translate, selection: spaced).hasSuffix("\n" + spaced))
        }

        @Test("E2: a custom action's own instructions go between its name and the original text")
        func aCustomActionCarriesItsInstructions() throws {
            let haiku = CustomQuickAction(name: "Haiku", instructions: "Turn it into a haiku.")
            let question = QuickActionFollowUp.question(for: .custom(haiku), selection: "The sky is blue.")
            #expect(question.hasPrefix("Haiku\n\nTurn it into a haiku.\n\n"))
            #expect(question.hasSuffix("\nThe sky is blue."))
            #expect(!question.contains(QuickActionPrompt.boundary))
        }

        @Test("E3: a follow-up sends the exchange before it, and saves the whole chat")
        func aFollowUpCarriesTheExchange() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            chat.startNewChat(question: "Question", answer: "Result")
            #expect(chat.session.messages.map(\.text) == ["Question", "Result"])
            #expect(chat.pastableResponse == "Result")
            let provider = Chat.ScriptedProvider(rounds: [[.text("Because"), .finished]])
            #expect(chat.send("Why?", using: provider))
            await Chat.settled(chat)
            #expect(provider.requests.last?.messages.map(\.text) == ["Question", "Result", "Why?"])
            #expect(provider.requests.last?.messages.map(\.role) == [.user, .assistant, .user])
            let stored = scratch.reopened().session(id: chat.session.id)
            #expect(stored?.messages.map(\.text) == ["Question", "Result", "Why?", "Because"])
        }

        @Test("E4: an exchange nobody asked about is never saved")
        func anUnaskedExchangeIsNotSaved() throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            chat.startNewChat(question: "Question", answer: "Result")
            #expect(chat.session.messages.count == 2)
            chat.setModel(.appleIntelligence)
            chat.startNewChat()
            #expect(chat.session.messages.isEmpty)
            let stored = scratch.reopened()
            stored.load()
            #expect(stored.conversations.isEmpty)
        }

        @Test("E5: the chat it replaces stays in history, and its unsent file goes")
        func theChatBeforeIsKept() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            chat.send("Ask A", using: Chat.ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
            await Chat.settled(chat)
            let earlier = chat.session.id
            chat.attach(Chat.image(1))
            chat.startNewChat(question: "Question", answer: "Result")
            #expect(chat.session.id != earlier)
            #expect(chat.session.messages.map(\.text) == ["Question", "Result"])
            #expect(chat.pendingAttachments.isEmpty)
            let stored = scratch.reopened()
            stored.load()
            #expect(stored.conversations.map(\.id) == [earlier])
            #expect(stored.session(id: earlier)?.messages.map(\.text) == ["Ask A", "Answer A"])
        }

        @Test("E6: ⌘J in the result panel continues in chat, and a plain J does not")
        func commandJContinuesInChat() throws {
            let panel = QuickActionPanel(content: NSView())
            var keys: [QuickActionPanel.Key] = []
            panel.onKey = { keys.append($0) }
            panel.sendEvent(try Self.j([], in: panel))
            #expect(keys.isEmpty)
            panel.sendEvent(try Self.j(.command, in: panel))
            #expect(keys == [.continueInChat])
        }

        @Test("R8: once a model can answer, ↵ over an empty field leaves no earlier refusal to show")
        func anEarlierRefusalIsForgotten() throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            chat.startNewChat(question: "Question", answer: "Result")
            chat.report("Add an API key in Settings.")
            #expect(!chat.send(" ", using: Chat.ScriptedProvider(rounds: [])))
            #expect(chat.notice == nil)
        }

        private static func j(_ modifiers: NSEvent.ModifierFlags, in panel: NSPanel) throws -> NSEvent {
            try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                    windowNumber: panel.windowNumber, context: nil, characters: "j",
                    charactersIgnoringModifiers: "j", isARepeat: false, keyCode: UInt16(kVK_ANSI_J)))
        }
    }
}
