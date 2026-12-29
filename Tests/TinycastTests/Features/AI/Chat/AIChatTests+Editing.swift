import AppKit
import Foundation
import Testing

@testable import Tinycast

/// Editing a sent question and asking again. The example numbers are the design's.
extension AISuite.AIChatTests {
    // MARK: Sending

    @Test("E1: an edited question replaces itself and its answer, and the turns before it stay")
    func editingTheLastQuestionAsksAgain() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        let provider = ScriptedProvider(rounds: [[.text("Answer B2"), .finished]])
        let question = try #require(chat.session.lastQuestion)
        #expect(chat.beginEditing(question.id, settingAside: "")?.text == "Ask B")
        #expect(chat.edit?.messageID == question.id)
        #expect(chat.send("Ask B2", using: provider))
        await Self.settled(chat)
        let expected = ["Ask A", "Answer A", "Ask B2", "Answer B2"]
        #expect(chat.session.messages.map(\.text) == expected)
        #expect(provider.requests.last?.messages.map(\.text) == ["Ask A", "Answer A", "Ask B2"])
        #expect(chat.edit == nil)
        #expect(scratch.reopened().session(id: chat.session.id)?.messages.map(\.text) == expected)
    }

    @Test("E2: editing an earlier question drops everything after it, on disk too")
    func editingAnEarlierQuestionDropsWhatFollowed() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        let provider = ScriptedProvider(rounds: [[.text("Answer A2"), .finished]])
        let first = try #require(chat.session.messages.first)
        try #require(chat.beginEditing(first.id, settingAside: "") != nil)
        #expect(chat.nextSession.messages.isEmpty, "what the context card counts as going out")
        #expect(chat.send("Ask A2", using: provider))
        await Self.settled(chat)
        #expect(chat.session.messages.map(\.text) == ["Ask A2", "Answer A2"])
        #expect(provider.requests.last?.messages.map(\.text) == ["Ask A2"])
        let stored = scratch.reopened().session(id: chat.session.id)
        #expect(stored?.messages.map(\.text) == ["Ask A2", "Answer A2"])
        #expect(try scratch.scalar("SELECT COUNT(*) FROM messages;") == 2)
    }

    /// The count is what it was, so a save that trusts the count would keep the old question.
    @Test("E3: with as many messages as before, the old question and its file still leave the disk")
    func anEditThatKeepsTheCountIsSaved() async throws {
        let scratch = try ChatScratch()
        let chat = AIChatState(history: scratch.store)
        chat.attach(Self.image(1))
        chat.send("Ask A", using: ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
        await Self.settled(chat)
        let first = try #require(chat.session.messages.first)
        try #require(chat.beginEditing(first.id, settingAside: "") != nil)
        chat.clearAttachments()
        chat.send("Ask A2", using: ScriptedProvider(rounds: [[.text("Answer A2"), .finished]]))
        await Self.settled(chat)
        let stored = try #require(scratch.reopened().session(id: chat.session.id))
        #expect(stored.messages.map(\.text) == ["Ask A2", "Answer A2"])
        #expect(stored.messages.map(\.id) == chat.session.messages.map(\.id))
        #expect(try scratch.scalar("SELECT COUNT(*) FROM message_images;") == 0)
    }

    /// Reinserting a kept message rewrites its pictures too, all on the main actor.
    @Test("R11: a save after an edit leaves the messages before it as they were stored")
    func savingAnEditLeavesEarlierMessagesAlone() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        chat.send("Ask C", using: ScriptedProvider(rounds: [[.text("Answer C"), .finished]]))
        await Self.settled(chat)
        try scratch.execute("UPDATE messages SET text = 'as stored' WHERE position = 0;")
        let second = chat.session.messages[2]
        try #require(chat.beginEditing(second.id, settingAside: "") != nil)
        chat.send("Ask B2", using: ScriptedProvider(rounds: [[.text("Answer B2"), .finished]]))
        await Self.settled(chat)
        #expect(
            scratch.reopened().session(id: chat.session.id)?.messages.map(\.text)
                == ["as stored", "Answer A", "Ask B2", "Answer B2"])
    }

    @Test("E5: what was in the composer before the edit is not sent, and its file comes back")
    func sendingAnEditHandsTheFilesBack() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        chat.attach(Self.image(7))
        let question = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(question.id, settingAside: "draft") != nil)
        #expect(chat.pendingAttachments.isEmpty)
        #expect(chat.edit?.draft == "draft")
        chat.send("Ask B2", using: ScriptedProvider(rounds: []))
        await Self.settled(chat)
        #expect(chat.session.lastQuestion?.text == "Ask B2")
        #expect(chat.session.lastQuestion?.images.isEmpty == true)
        #expect(chat.pendingAttachments.map(\.name) == ["shot-7.png"])
    }

    @Test("E6: the question's files come back with it, and can be dropped or added to")
    func anEditCarriesItsFiles() async throws {
        let scratch = try ChatScratch()
        let chat = AIChatState(history: scratch.store)
        chat.attach(Self.image(1))
        chat.attach(Self.note("a.txt"))
        chat.send("Ask A", using: ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
        await Self.settled(chat)
        let sent = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(sent.id, settingAside: "") != nil)
        #expect(chat.pendingAttachments.compactMap(\.image) == sent.images)
        #expect(chat.pendingAttachments.compactMap(\.document) == sent.documents)
        #expect(chat.pendingAttachments.last?.name == "a.txt")
        chat.removeAttachment(try #require(chat.pendingAttachments.first { $0.image != nil }).id)
        chat.attach(Self.note("b.txt"))
        chat.send("Ask A2", using: ScriptedProvider(rounds: []))
        await Self.settled(chat)
        #expect(chat.session.lastQuestion?.images.isEmpty == true)
        #expect(chat.session.lastQuestion?.documents.map(\.name) == ["a.txt", "b.txt"])
        #expect(chat.pendingAttachments.isEmpty)
    }

    /// Both are named "Image", so Quick AI's menu tells them apart by picture alone.
    @Test("R6: pictures brought back get a small preview each, for the chip and the menu", .timeLimit(.minutes(1)))
    func picturesBroughtBackArePreviewed() async throws {
        let scratch = try ChatScratch()
        let chat = AIChatState(history: scratch.store)
        for _ in 0..<2 { chat.attach(try Self.picture(edge: 400)) }
        chat.send("Ask A", using: ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
        await Self.settled(chat)
        let sent = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(sent.id, settingAside: "") != nil)
        let staged = chat.pendingAttachments
        #expect(staged.allSatisfy { $0.preview == nil }, "scaled off the main actor, not in the way of the edit")
        for await done in Observations({ chat.pendingAttachments.allSatisfy { $0.preview != nil } }) where done {
            break
        }
        #expect(chat.pendingAttachments.map(\.id) == staged.map(\.id))
        for attachment in chat.pendingAttachments {
            let preview = try #require(attachment.preview.flatMap(NSBitmapImageRep.init(data:)))
            #expect(preview.pixelsWide == 40)
            guard case .thumbnail(attachment.id, attachment.preview) = attachment.menuIcon else {
                Issue.record("the menu shows \(attachment.menuIcon)")
                continue
            }
        }
    }

    @Test("E7: an edit emptied of text and files is not sent and stays open")
    func anEmptyEditIsNotSent() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        let before = chat.session
        let first = try #require(chat.session.messages.first)
        try #require(chat.beginEditing(first.id, settingAside: "") != nil)
        #expect(!chat.send(" \n", using: ScriptedProvider(rounds: [])))
        #expect(chat.session == before)
        #expect(chat.edit?.messageID == first.id)
    }

    // MARK: Cancelling

    @Test("E4: a cancelled edit changes nothing and hands the draft and its file back")
    func cancellingLeavesTheChatAlone() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        let before = chat.session
        chat.attach(Self.image(7))
        let first = try #require(chat.session.messages.first)
        try #require(chat.beginEditing(first.id, settingAside: "draft") != nil)
        chat.attach(Self.image(8))
        #expect(chat.endEditing() == "draft")
        #expect(chat.edit == nil)
        #expect(chat.session == before)
        #expect(chat.pendingAttachments.map(\.name) == ["shot-7.png"])
        #expect(
            scratch.reopened().session(id: chat.session.id)?.messages.map(\.text)
                == before.messages.map(\.text))
        #expect(chat.endEditing() == nil, "nothing left to cancel")
    }

    @Test("E10: moving to another question still hands the first draft back")
    func movingToAnotherQuestionKeepsTheFirstDraft() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        chat.attach(Self.image(7))
        let last = try #require(chat.session.lastQuestion)
        let first = try #require(chat.session.messages.first)
        try #require(chat.beginEditing(last.id, settingAside: "draft") != nil)
        #expect(chat.beginEditing(first.id, settingAside: "Ask B, half changed")?.text == "Ask A")
        #expect(chat.endEditing() == "draft")
        #expect(chat.pendingAttachments.map(\.name) == ["shot-7.png"])
    }

    // MARK: When it is refused

    @Test("E8: no question can be edited while a reply is arriving")
    func anArrivingReplyRefusesAnEdit() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        #expect(chat.canEditMessages)
        let stalled = StalledProvider()
        chat.send("Ask C", using: stalled)
        let first = try #require(chat.session.messages.first)
        #expect(!chat.canEditMessages)
        #expect(chat.beginEditing(first.id, settingAside: "") == nil)
        #expect(chat.edit == nil)
        stalled.finishAll()
        await Self.settled(chat)
        #expect(chat.canEditMessages)
    }

    @Test("R1: only a question can be edited, and an empty chat has none")
    func onlyAQuestionCanBeEdited() async throws {
        let scratch = try ChatScratch()
        #expect(!AIChatState(history: scratch.store).canEditMessages)
        let chat = await Self.twoTurns(scratch)
        let reply = try #require(chat.session.messages.last)
        #expect(chat.beginEditing(reply.id, settingAside: "") == nil)
        #expect(chat.beginEditing(UUID(), settingAside: "") == nil)
        #expect(chat.edit == nil)
    }

    @Test("E9: Regenerate waits until the edit is sent or cancelled")
    func regenerateWaitsForTheEdit() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        let before = chat.session
        #expect(chat.canRegenerate)
        let question = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(question.id, settingAside: "") != nil)
        #expect(!chat.canRegenerate)
        #expect(!chat.regenerate(using: ScriptedProvider(rounds: [])))
        #expect(chat.session == before)
    }

    // MARK: Leaving

    @Test("E11: a new, opened or deleted chat ends the edit and drops what was set aside", arguments: 0..<3)
    func leavingTheChatEndsTheEdit(_ way: Int) async throws {
        let scratch = try ChatScratch()
        let other = scratch.saved("Stored", at: Date(timeIntervalSince1970: 3_000))
        let chat = await Self.twoTurns(scratch)
        chat.attach(Self.image(7))
        let question = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(question.id, settingAside: "draft") != nil)
        chat.draft = "Ask B, half changed"
        switch way {
        case 0: chat.startNewChat()
        case 1: #expect(chat.open(id: other))
        default: chat.delete(id: chat.session.id)
        }
        #expect(chat.edit == nil)
        #expect(chat.pendingAttachments.isEmpty)
        #expect(chat.draft.isEmpty, "an edit of a chat that is gone is not the next chat's draft")
    }

    @Test("E12: ⌘J takes the edit to the window, and cancelling there hands Quick AI's line back")
    func theWindowTakesTheEditOver() async throws {
        let scratch = try ChatScratch()
        let chats = AIChatSurfacesState(history: scratch.store)
        chats.quickAI.send("Ask A", using: ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
        await Self.settled(chats.quickAI)
        let question = try #require(chats.quickAI.session.lastQuestion)
        try #require(chats.quickAI.beginEditing(question.id, settingAside: "typed") != nil)
        chats.continueQuickAIInWindow(draft: "Ask A, half changed")
        #expect(chats.window.edit?.messageID == question.id)
        #expect(chats.window.draft == "Ask A, half changed")
        #expect(chats.window.endEditing() == "typed")
        #expect(chats.quickAI.edit == nil)
    }

    @Test("R9: opened from a list, a chat leaves its edit behind with the line that held it", arguments: [true, false])
    func openingTheChatAgainEndsTheEdit(_ inWindow: Bool) async throws {
        let scratch = try ChatScratch()
        let chats = AIChatSurfacesState(history: scratch.store)
        let chat = chats.quickAI
        chat.send("Ask A", using: ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
        await Self.settled(chat)
        chat.attach(Self.image(7))
        let question = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(question.id, settingAside: "typed") != nil)
        #expect(inWindow ? chats.openInWindow(id: chat.session.id) : chats.openInQuickAI(id: chat.session.id))
        #expect((inWindow ? chats.window : chats.quickAI) === chat)
        #expect(chat.edit == nil)
        #expect(chat.pendingAttachments.map(\.name) == ["shot-7.png"])
    }

    @Test(
        "R9: Quick AI's half-changed text goes with its edit, on screen or a step behind",
        arguments: [0, 1, 2, 3], [true, false])
    func anEndedEditTakesItsQueryAlong(_ way: Int, behindHistory: Bool) async throws {
        let scratch = try ChatScratch()
        let chats = AIChatSurfacesState(history: scratch.store)
        let palette = PaletteState()
        chats.onQuickAIEditEnded = { palette.clearQuery(of: .ai) }
        // The one shown after the chat moved to the window has to be wired as the first was.
        chats.quickAI.send("Moved", using: ScriptedProvider(rounds: []))
        await Self.settled(chats.quickAI)
        chats.continueQuickAIInWindow()
        let chat = chats.quickAI
        chat.send("Ask A", using: ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
        await Self.settled(chat)
        let id = chat.session.id
        palette.prepare(mode: .ai)
        let question = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(question.id, settingAside: "") != nil)
        palette.query = "Ask A, half changed"
        if behindHistory { palette.push(mode: .aiHistory) }
        switch way {
        case 0: chats.delete(id: id)
        case 1: chats.deleteAll()
        case 2: #expect(chats.openInWindow(id: id))
        default: _ = chat.endEditing()
        }
        if behindHistory { try #require(palette.pop()) }
        #expect(palette.mode == .ai)
        #expect(palette.query.isEmpty)
    }

    @Test("R9: an edit that ends in the window leaves Quick AI's line alone")
    func aWindowEditLeavesTheQueryAlone() async throws {
        let scratch = try ChatScratch()
        let chats = AIChatSurfacesState(history: scratch.store)
        var ended = 0
        chats.onQuickAIEditEnded = { ended += 1 }
        chats.quickAI.send("Ask A", using: ScriptedProvider(rounds: []))
        await Self.settled(chats.quickAI)
        let question = try #require(chats.quickAI.session.lastQuestion)
        try #require(chats.quickAI.beginEditing(question.id, settingAside: "") != nil)
        chats.continueQuickAIInWindow(draft: "Ask A, half changed")
        #expect(chats.window.endEditing() != nil)
        #expect(ended == 0)
    }

    @Test("E13: reopening the window never replaces a chat being edited, even with nothing typed")
    func theOpenPolicyKeepsAnEdit() async throws {
        let scratch = try ChatScratch()
        let chats = AIChatSurfacesState(history: scratch.store)
        chats.window.send("Ask A", using: ScriptedProvider(rounds: [[.text("Answer A"), .finished]]))
        await Self.settled(chats.window)
        let chat = chats.window
        let question = try #require(chat.session.lastQuestion)
        try #require(chat.beginEditing(question.id, settingAside: "") != nil)
        chats.applyWindowOpenPolicy(opensTo: .newConversation, newAfter: .never)
        #expect(chats.window === chat)
        _ = chat.endEditing()
        chats.applyWindowOpenPolicy(opensTo: .newConversation, newAfter: .never)
        #expect(chats.window !== chat)
    }

    // MARK: Titles

    @Test("E14: only a new first question gives up the generated title, and a rename stays", arguments: [true, false])
    func aNewFirstQuestionIsNamedAgain(_ first: Bool) async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        let id = chat.session.id
        scratch.store.setGeneratedTitle("About A", id: id)
        scratch.store.rename(id: id, to: "Mine")
        let question = try #require(first ? chat.session.messages.first : chat.session.lastQuestion)
        try #require(chat.beginEditing(question.id, settingAside: "") != nil)
        #expect(chat.isEditingFirstMessage == first)
        chat.send("Ask again", using: ScriptedProvider(rounds: []))
        await Self.settled(chat)
        for store in [scratch.store, scratch.reopened()] {
            store.load()
            let saved = try #require(store.conversation(id: id))
            #expect(saved.generatedTitle == (first ? nil : "About A"))
            #expect(saved.customTitle == "Mine")
            #expect(saved.title == (first ? "Ask again" : "Ask A"))
        }
    }

    @Test("R10: a title given up on one Mac is given up in the other's file as well")
    func aTitleGivenUpIsSynced() async throws {
        let scratch = try ChatScratch()
        let chat = await Self.twoTurns(scratch)
        let id = chat.session.id
        scratch.store.setGeneratedTitle(nil, id: id)
        let payload = ChatSyncPayload(
            session: chat.session, conversation: try #require(scratch.store.conversation(id: id)))
        scratch.store.setGeneratedTitle("About A", id: id)
        #expect(scratch.store.applySynced(payload))
        let reopened = scratch.reopened()
        reopened.load()
        #expect(try #require(reopened.conversation(id: id)).generatedTitle == nil)
    }

    // MARK: Addressed questions

    @Test(
        "E15: a question addressed to a server comes back with its handle while the server is there",
        arguments: [("github", "@github list my issues"), ("gone", "list my issues"), (nil, "list my issues")])
    func anAddressComesBackWithItsQuestion(_ slug: String?, _ expected: String) {
        let slugs: Set<String> = ["github", "files"]
        let text = MCPComposerAddress.compose(slug: slug, text: "list my issues", slugs: slugs)
        #expect(text == expected)
        let parsed = MCPComposerAddress.parse(text, slugs: slugs)
        #expect(parsed.slug == (slug == "github" ? slug : nil))
        #expect(parsed.rest == "list my issues")
    }

    // MARK: Fixtures

    private static func twoTurns(_ scratch: ChatScratch) async -> AIChatState {
        let chat = AIChatState(history: scratch.store)
        let provider = ScriptedProvider(rounds: [
            [.text("Answer A"), .finished], [.text("Answer B"), .finished]
        ])
        for question in ["Ask A", "Ask B"] {
            chat.send(question, using: provider)
            await settled(chat)
        }
        return chat
    }

    private static func picture(edge: Int) throws -> ChatAttachment {
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: edge, pixelsHigh: edge, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        return ChatAttachment(
            payload: .image(AIImage(data: png, mimeType: "image/png")), name: "shot.png", preview: nil)
    }

    private static func note(_ name: String) -> ChatAttachment {
        ChatAttachment(
            payload: .document(AIDocument(data: Data("x".utf8), mimeType: "text/plain", name: name)),
            name: name, preview: nil)
    }
}
