import AppKit
import SwiftUI
import Testing

@testable import Bellpull

/// Presets that open in Quick AI, and what the window takes over from it.
extension AISuite.ChatPresetCoordinatorTests {
    private nonisolated static let sonnet = AIModelSelection.claude(model: "sonnet", effort: "high")
    private nonisolated static let opus = AIModelSelection.claude(model: "opus", effort: nil)
    private nonisolated static let noFiles = ChatToolScope(isEnabled: true, excluded: ["files"])

    // MARK: Calling one

    @Test("E10: a preset set to Quick AI opens there and is still on the chat once a message is sent")
    func aPresetOpensInQuickAI() async throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", model: Self.sonnet, toolScope: Self.noFiles, opensIn: .quickAI)
        mac.coordinator.startChat(presetID: comic.id)
        #expect(mac.shown == [.quickAI])
        let chat = mac.chats.quickAI
        #expect(chat.session.preset == comic.stamp)
        #expect(chat.session.model == Self.sonnet)
        #expect(chat.toolScope == Self.noFiles)
        #expect(chat.session.messages.isEmpty, "nothing is sent")
        #expect(mac.chats.window.session.preset == nil)
        chat.send("Hi", using: AISuite.AIChatTests.ScriptedProvider(rounds: [[.text("Yo"), .finished]]))
        await AISuite.AIChatTests.settled(chat)
        #expect(chat.session.preset == comic.stamp)
    }

    @Test("R7: an empty Quick AI chat keeps its staged file when a preset is called")
    func anEmptyQuickAIChatKeepsItsFile() throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", opensIn: .quickAI)
        let chat = mac.chats.quickAI
        chat.attach(AISuite.AIChatTests.image(1))
        mac.coordinator.startChat(presetID: comic.id)
        #expect(chat.session.preset == comic.stamp)
        #expect(chat.pendingAttachments.count == 1)
    }

    @Test("R7: an empty chat's old error goes when a preset is called", arguments: [ChatPreset.Surface.window, .quickAI])
    func anOldErrorGoes(_ surface: ChatPreset.Surface) throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", opensIn: surface)
        let chat = surface == .window ? mac.chats.window : mac.chats.quickAI
        chat.report("That model is off.")
        mac.coordinator.startChat(presetID: comic.id)
        #expect(chat.session.preset == comic.stamp)
        #expect(chat.notice == nil)
    }

    @Test("E18: a reply still arriving in Quick AI stops and is saved")
    func anAnsweringQuickAIChatStopsAndIsSaved() throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", opensIn: .quickAI)
        let stalled = AISuite.AIChatTests.StalledProvider()
        mac.chats.quickAI.send("Quick question", using: stalled)
        let answering = mac.chats.quickAI.session.id
        mac.coordinator.startChat(presetID: comic.id)
        let chat = mac.chats.quickAI
        #expect(chat.session.id != answering)
        #expect(chat.session.messages.isEmpty)
        #expect(!chat.isStreaming)
        #expect(chat.session.preset == comic.stamp)
        #expect(mac.chats.answeringIDs.isEmpty)
        #expect(mac.history.session(id: answering)?.messages.first?.text == "Quick question")
        #expect(mac.history.session(id: answering)?.messages.last?.state == .failed)
        stalled.finishAll()
    }

    @Test("R13: a preset set to Quick AI is refused on Apple Intelligence too")
    func appleIntelligenceIsRefusedInQuickAIToo() throws {
        let mac = try Mac(appleIntelligence: true)
        mac.expectRefusal(of: try mac.save("html comic", opensIn: .quickAI))
    }

    @Test("E14: picked in the window, a preset set to Quick AI stays in the window")
    func aPresetPickedInTheWindowStaysThere() throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", opensIn: .quickAI)
        #expect(mac.chats.window.usePreset(comic))
        #expect(mac.chats.window.session.preset == comic.stamp)
        #expect(mac.chats.quickAI.session.preset == nil)
        #expect(mac.shown.isEmpty)
    }

    // MARK: Leaving one unused

    @Test("E11: a preset nothing was sent with is dropped, and a staged file is not", arguments: [false, true])
    func anUnusedPresetIsDropped(_ withFile: Bool) throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", model: Self.sonnet, toolScope: Self.noFiles, opensIn: .quickAI)
        mac.coordinator.startChat(presetID: comic.id)
        let chat = mac.chats.quickAI
        if withFile { chat.attach(AISuite.AIChatTests.image(1)) }
        mac.chats.dropUnusedQuickAIPreset()
        #expect(chat.session.preset == nil)
        #expect(chat.session.model == nil)
        #expect(chat.toolScope == ChatToolScope())
        #expect(chat.pendingAttachments.count == (withFile ? 1 : 0))
    }

    @Test("R11: a chat already started keeps its preset, and one without a preset keeps its model")
    func onlyAnUnusedPresetIsDropped() async throws {
        let mac = try Mac()
        let chat = mac.chats.quickAI
        chat.setModel(Self.opus)
        mac.chats.dropUnusedQuickAIPreset()
        #expect(chat.session.model == Self.opus)
        let comic = try mac.save("html comic", opensIn: .quickAI)
        mac.coordinator.startChat(presetID: comic.id)
        chat.send("Hi", using: AISuite.AIChatTests.ScriptedProvider(rounds: [[.text("Yo"), .finished]]))
        await AISuite.AIChatTests.settled(chat)
        mac.chats.dropUnusedQuickAIPreset()
        #expect(chat.session.preset == comic.stamp)
    }

    // MARK: Moving to the window

    @Test("E12: an empty window chat takes the preset and model over and keeps its own file and line")
    func anEmptyWindowChatTakesThePresetOver() throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", model: Self.sonnet, opensIn: .quickAI)
        let window = mac.chats.window
        window.attach(AISuite.AIChatTests.image(1))
        window.draft = "xyz"
        mac.coordinator.startChat(presetID: comic.id)
        mac.chats.quickAI.setModel(Self.opus)
        mac.chats.quickAI.toolScope = Self.noFiles
        // What moves is the chat's own setup, so a preset gone from the store changes nothing.
        try mac.presets.remove(id: comic.id)
        mac.chats.continueQuickAIInWindow(draft: "abc")
        #expect(mac.chats.window === window)
        let moved = try #require(window.session.preset)
        #expect(moved.presetID == comic.id)
        #expect((moved.name, moved.symbol) == (comic.name, comic.symbol))
        #expect(moved.instructions == comic.instructions)
        #expect(window.session.model == Self.opus)
        #expect(window.toolScope == Self.noFiles)
        #expect(window.pendingAttachments.count == 1)
        #expect(window.draft == "xyz\nabc")
        #expect(mac.chats.quickAI.session.preset == nil, "it moved, so Quick AI is plain again")
    }

    @Test("E12: a window chat with messages gives way to the preset's empty one")
    func aStartedWindowChatGivesWay() async throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", model: Self.sonnet, opensIn: .quickAI)
        let stalled = AISuite.AIChatTests.StalledProvider()
        let answering = mac.chats.window
        answering.send("Still going", using: stalled)
        answering.draft = "xyz"
        mac.coordinator.startChat(presetID: comic.id)
        mac.chats.continueQuickAIInWindow(draft: "abc")
        #expect(mac.chats.window !== answering)
        #expect(mac.chats.window.session.preset == comic.stamp)
        #expect(mac.chats.window.session.model == Self.sonnet)
        #expect(mac.chats.window.session.messages.isEmpty)
        #expect(mac.chats.window.draft == "abc")
        #expect(mac.chats.quickAI.session.preset == nil)
        #expect(answering.isStreaming)
        stalled.finishAll()
        await AISuite.AIChatTests.settled(answering)
        #expect(mac.history.conversation(id: answering.session.id) != nil)
    }

    @Test("R12: with a file staged in Quick AI the whole chat moves, preset included")
    func aStagedFileMovesTheWholeChat() throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", opensIn: .quickAI)
        let window = mac.chats.window
        window.draft = "xyz"
        mac.coordinator.startChat(presetID: comic.id)
        mac.chats.quickAI.attach(AISuite.AIChatTests.image(1))
        mac.chats.continueQuickAIInWindow(draft: "abc")
        #expect(mac.chats.window !== window)
        #expect(mac.chats.window.session.preset == comic.stamp)
        #expect(mac.chats.window.pendingAttachments.count == 1)
        #expect(mac.chats.window.draft == "abc")
    }

    // MARK: Saving

    @Test("E13: a file without the field opens in the window, and saving it unchanged keeps its bytes")
    func aPresetWithoutTheFieldKeepsItsBytes() throws {
        let mac = try Mac()
        let comic = try mac.save("html comic", model: Self.sonnet)
        let saved = try Data(contentsOf: mac.file)
        #expect(!String(decoding: saved, as: UTF8.self).contains("opensIn"))
        mac.presets.load()
        #expect(mac.presets.presets == [comic])
        mac.coordinator.startChat(presetID: comic.id)
        #expect(mac.shown == [.window])
        // The editor offers no "not set", so an untouched preset comes back as the window.
        var edited = comic
        edited.opensIn = .window
        try mac.presets.update(edited)
        #expect(mac.presets.presets == [comic])
        #expect(try Data(contentsOf: mac.file) == saved)
        edited.opensIn = .quickAI
        try mac.presets.update(edited)
        mac.presets.load()
        #expect(mac.presets.presets.map(\.opensIn) == [.quickAI])
        edited.opensIn = .window
        try mac.presets.update(edited)
        #expect(try Data(contentsOf: mac.file) == saved)
    }

    // MARK: Aliases

    @Test("E19: an alias set or cleared in Settings' process reaches the launcher")
    func anAliasFromSettingsReachesTheLauncher() throws {
        let mac = try Mac()
        let comic = try mac.save("html comic")
        let settings = mac.settingsAliases()
        settings.setAlias("zq", for: comic.entryID)
        #expect(!mac.found("zq").contains(comic.entryID))
        mac.aliases.reload()
        #expect(mac.found("zq").first == comic.entryID)
        settings.setAlias("", for: comic.entryID)
        mac.aliases.reload()
        #expect(!mac.found("zq").contains(comic.entryID))
    }

    // MARK: The header

    /// The search field gives up exactly this much, so a wrong number runs the row off the panel.
    @Test("R10: the preset's pill is as wide as it says, and a long name stops growing", arguments: [1, 1.25])
    func thePillIsAsWideAsItSays(_ scale: CGFloat) {
        let metrics = InterfaceMetrics(scale: scale)
        let names = ["SEO", "網頁漫畫", String(repeating: "html comic ", count: 6), String(repeating: "漫", count: 60)]
        let widths = names.map { name in
            let stamp = ChatPreset(name: name, instructions: "Draw.").stamp
            let pill = NSHostingView(rootView: ChatPresetPill(stamp: stamp).environment(\.metrics, metrics))
            let width = ChatPresetPill.width(for: stamp, metrics)
            #expect(abs(pill.fittingSize.width - width) <= 1, "\(name)")
            return width
        }
        #expect(widths[0] < widths[2])
        #expect(widths[2] == widths[3])
    }
}
