import Foundation
import Testing

@testable import Bellpull

extension AISuite {
    /// Which reply Quick AI pastes, and when ↵ does it. The example numbers are the design's.
    @MainActor
    @Suite("Paste Last Response")
    struct PasteLastResponseTests {
        private typealias Chat = AIChatTests

        private static func asked(
            _ chat: AIChatState, question: String = "Ask A", _ events: [AIStreamEvent]
        ) async {
            chat.send(question, using: Chat.ScriptedProvider(rounds: [events]))
            await Chat.settled(chat)
        }

        private static func answered(
            _ scratch: Chat.ChatScratch, _ answer: String = "Answer A"
        ) async -> AIChatState {
            let chat = AIChatState(history: scratch.store)
            await asked(chat, [.text(answer), .finished])
            return chat
        }

        @Test("E1: ↵ over an empty field pastes the finished reply", arguments: ["", "  ", "\n"])
        func returnPastesTheFinishedReply(_ query: String) async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            #expect(chat.pastableResponse == "Answer A")
            #expect(chat.returnAction(for: query, defaultAction: .paste) == .perform(.paste))
        }

        @Test("E1: a saved chat opened again pastes the same reply")
        func aReopenedChatPastes() async throws {
            let scratch = try Chat.ChatScratch()
            let id = await Self.answered(scratch).session.id
            let chat = AIChatState(history: scratch.reopened())
            #expect(chat.open(id: id))
            #expect(chat.pastableResponse == "Answer A")
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .perform(.paste))
        }

        @Test("E2: ↵ still sends what is typed or attached, and the reply can be pasted another way")
        func returnSendsWhatIsThere() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            #expect(chat.returnAction(for: "Ask B", defaultAction: .paste) == .send)
            #expect(chat.pastableResponse == "Answer A")
            chat.attach(Chat.image(1))
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
            #expect(chat.pastableResponse == "Answer A")
        }

        @Test("E2: ↵ does not paste while an attached file is still being read")
        func returnWaitsForAFileBeingRead() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            chat.stagingReads += 1
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
            #expect(chat.pastableResponse == "Answer A")
            chat.stagingReads -= 1
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .perform(.paste))
        }

        @Test("E2: ↵ over a question emptied while editing does not paste")
        func returnDoesNotPasteWhileEditing() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            let question = try #require(chat.session.lastQuestion)
            try #require(chat.beginEditing(question.id, settingAside: "") != nil)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
            #expect(chat.pastableResponse == "Answer A")
        }

        @Test("E3: while a reply arrives ↵ stops it, and the reply before it is not offered instead")
        func aReplyStillArrivingIsNotPasted() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            let stalled = Chat.StalledProvider()
            chat.send("Ask B", using: stalled)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .stop)
            #expect(chat.pastableResponse == nil)
            stalled.finishAll()
            await Chat.settled(chat)
            #expect(chat.pastableResponse == "done")
        }

        @Test("E4: a reply that failed is not pasted, nor the one before it")
        func aFailedReplyIsNotPasted() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            await Self.asked(chat, question: "Ask B", [.text("Half an")])
            #expect(chat.session.messages.last?.state == .failed)
            #expect(chat.pastableResponse == nil)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
        }

        @Test("E4: a reply the reader stopped is not pasted")
        func aStoppedReplyIsNotPasted() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch)
            let stalled = Chat.StalledProvider()
            chat.send("Ask B", using: stalled)
            chat.cancel()
            stalled.finishAll()
            #expect(chat.pastableResponse == nil)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
        }

        @Test("E4: a reply with no text, and an empty chat, have nothing to paste")
        func nothingToPaste() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            #expect(chat.pastableResponse == nil)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
            await Self.asked(chat, [.finished])
            #expect(chat.session.messages.last?.state == .complete)
            #expect(chat.pastableResponse == nil)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
        }

        @Test("E4: a reply saved with no text stays unpastable in the app's other language", arguments: ["No response", "無回應"])
        func anEmptyReplySavedInEitherLanguage(_ placeholder: String) async throws {
            let scratch = try Chat.ChatScratch()
            let id = await Self.answered(scratch, placeholder).session.id
            let chat = AIChatState(history: scratch.reopened())
            try #require(chat.open(id: id))
            #expect(chat.pastableResponse == nil)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
        }

        @Test("E5: the Markdown goes over as written, without thinking or suggested replies")
        func onlyTheAnswerIsPasted() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            await Self.asked(
                chat,
                [.reasoning("Let me think"), .text("**Yes**\n\n```choices\nWhy?\nMore\n```"), .finished])
            #expect(chat.pastableResponse == "**Yes**")
        }

        @Test("E5: a reply of nothing but suggested replies has nothing to paste")
        func suggestedRepliesAloneAreNotPasted() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch, "```choices\nWhy?\nMore\n```")
            #expect(chat.pastableResponse == nil)
            #expect(chat.returnAction(for: "", defaultAction: .paste) == .send)
        }

        /// The transcript hides these too, though the fence may not start a line of the whole text.
        @Test(
            "E5: suggested replies after a search are left out, and the text around it stays as written",
            arguments: [
                ("It is **raining**", "", "It is **raining**"),
                ("Let me look.\n\n", "", "Let me look."),
                ("Let me look.", "\n\nIt is **raining**.\n\n", "Let me look.\n\nIt is **raining**."),
                ("It is", " **raining**.\n", "It is **raining**."),
                ("- one", "\n- two\n\n", "- one\n- two")
            ])
        func suggestedRepliesAfterASearchAreLeftOut(
            _ before: String, _ after: String, _ pasted: String
        ) async throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            await Self.asked(
                chat,
                [
                    .text(before), .searching("weather"), .searched("weather"),
                    .text(after + "```choices\nWhy?\nMore\n```"), .finished
                ])
            #expect(chat.pastableResponse == pasted)
        }

        /// Text segments, with a search between each two and after the last.
        @Test(
            "E5: suggested replies are left out of whichever part of the reply they end",
            arguments: [
                (["It is raining.", choices], "It is raining."),
                (["It is raining.", choices, "Bye."], "It is raining.Bye."),
                (
                    ["Let me check.\n\n" + choices, "\n\nIt is raining.\n\n" + choices],
                    "Let me check.\n\nIt is raining."
                ),
                (["Hi\n```choices\nA", "\n\nThe answer."], "Hi\n\nThe answer."),
                (["Choices:", "\n\n- Tea\n- Coffee"], "Choices:\n\n- Tea\n- Coffee")
            ])
        func suggestedRepliesInAnyPartAreLeftOut(_ parts: [String], _ pasted: String) async throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            await Self.asked(
                chat, parts.flatMap { [.text($0), .searching("weather"), .searched("weather")] } + [.finished])
            #expect(chat.pastableResponse == pasted)
        }

        private nonisolated static let choices = "```choices\nWhy?\nMore\n```"

        @Test("E5: a reply with nothing to leave out keeps its outer whitespace")
        func aPlainReplyIsPastedAsWritten() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = await Self.answered(scratch, "    let a = 1\n")
            #expect(chat.pastableResponse == "    let a = 1\n")
        }

        @Test("E5: a sentence broken by a search is pasted unbroken")
        func aSentenceAroundASearchIsWhole() async throws {
            let scratch = try Chat.ChatScratch()
            let chat = AIChatState(history: scratch.store)
            await Self.asked(
                chat,
                [
                    .text("It is "), .searching("weather"), .searched("weather"),
                    .text("**raining**"), .finished
                ])
            #expect(chat.pastableResponse == "It is **raining**")
        }
    }
}
