import Carbon.HIToolbox
import Foundation
import Testing

@testable import Bellpull

extension AISuite {
    /// A preset's own hotkey and deep link. The example numbers are that design's.
    @MainActor
    @Suite("Chat Preset Hotkeys", .timeLimit(.minutes(1)))
    struct ChatPresetHotKeyTests {
        private typealias Mac = ChatPresetCoordinatorTests.Mac
        private let chord = HotKeyBinding.combo(
            KeyShortcut(carbonKeyCode: kVK_F18, carbonModifiers: controlKey | optionKey))

        // MARK: Pressing it

        @Test("E2, E3: a press opens an empty chat, the next one closes it and the third brings it back")
        func aSecondPressClosesAnUnusedChat() throws {
            let mac = try Mac()
            let comic = try mac.save("html comic")
            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.shown == [.window])
            let chat = mac.chats.window
            #expect(chat.session.preset == comic.stamp)
            #expect(chat.session.messages.isEmpty, "nothing is sent")
            chat.attach(AIChatTests.image(1))
            chat.draft = "abc"

            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.closed == [.window])
            #expect(mac.shown == [.window])

            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.shown == [.window, .window])
            #expect(mac.closed == [.window])
            #expect(mac.chats.window === chat)
            #expect(chat.session.preset == comic.stamp)
            #expect(chat.pendingAttachments.count == 1)
            #expect(chat.draft == "abc")
        }

        @Test(
            "E4: once a message is sent, a press starts another chat",
            arguments: [ChatPreset.Surface.window, .quickAI])
        func aUsedChatIsNotClosed(_ surface: ChatPreset.Surface) async throws {
            let mac = try Mac()
            let comic = try mac.save("html comic", opensIn: surface)
            mac.coordinator.toggleChat(presetID: comic.id)
            func current() -> AIChatState { surface == .window ? mac.chats.window : mac.chats.quickAI }
            let used = current().session.id
            current().send("Hi", using: AIChatTests.ScriptedProvider(rounds: [[.text("Yo"), .finished]]))
            await AIChatTests.settled(current())
            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.closed.isEmpty)
            #expect(mac.shown == [surface, surface])
            #expect(mac.keptChats == [true, false])
            #expect(current().session.id != used)
            #expect(current().session.messages.isEmpty)
            #expect(current().session.preset == comic.stamp)
        }

        @Test("E5: a window behind another app, or with another preset, is brought up rather than closed")
        func onlyItsOwnChatInFrontCloses() throws {
            let mac = try Mac()
            let comic = try mac.save("html comic")
            let reviewer = try mac.save("Reviewer")
            mac.coordinator.toggleChat(presetID: comic.id)
            mac.front = nil
            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.shown == [.window, .window])
            mac.coordinator.toggleChat(presetID: reviewer.id)
            #expect(mac.shown == [.window, .window, .window])
            #expect(mac.chats.window.session.preset == reviewer.stamp)
            #expect(mac.closed.isEmpty)
        }

        @Test("E6: Quick AI closes on the second press, and the window is no reason to")
        func quickAICloses() throws {
            let mac = try Mac()
            let pad = try mac.save("Sketch Pad", opensIn: .quickAI)
            // Picked in the window, which isn't where its hotkey opens it.
            mac.chats.window.usePreset(pad)
            mac.front = .window
            mac.coordinator.toggleChat(presetID: pad.id)
            #expect(mac.shown == [.quickAI])
            #expect(mac.closed.isEmpty)
            #expect(mac.chats.quickAI.session.preset == pad.stamp)
            mac.coordinator.toggleChat(presetID: pad.id)
            #expect(mac.closed == [.quickAI])
            #expect(mac.shown == [.quickAI])
        }

        @Test("R2: a preset that would run on Apple Intelligence is refused as from the launcher")
        func appleIntelligenceIsRefused() throws {
            let mac = try Mac(appleIntelligence: true)
            let comic = try mac.save("html comic")
            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.shown.isEmpty)
            #expect(mac.needingModel == [comic])
        }

        @Test("E8: a press does nothing while AI is off")
        func nothingHappensWhileAIIsOff() throws {
            let mac = try Mac()
            let comic = try mac.save("html comic")
            mac.isEnabled = false
            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.shown.isEmpty)
            mac.isEnabled = true
            mac.coordinator.toggleChat(presetID: comic.id)
            #expect(mac.shown == [.window])
        }

        // MARK: Keeping it

        @Test("E1: a preset's row takes a hotkey from the actions menu, and its press reaches the preset")
        func aRowTakesAHotKey() async throws {
            let mac = try Mac()
            let row = AppEntry(try mac.save("html comic"))
            let id = try #require(ChatPreset.id(fromEntryID: row.id))
            let menu = EntryHotKeyCoordinator(
                hotKeys: mac.hotKeys, appIndex: mac.index,
                record: { _, action, _ in mac.hotKeys.setBinding(chord, for: action) }, warn: { _ in })
            #expect(menu.actionTitle(for: row) == "Add Hotkey…")
            #expect(await menu.editHotKey(of: row))
            #expect(menu.actionTitle(for: row) == "Edit Hotkey…")
            #expect(row.hotKeyAction == .chatPreset(id: id))

            let (hotKeys, center) = mac.relaunchedHotKeys()
            #expect(hotKeys.binding(for: .chatPreset(id: id)) == chord)
            var pressed: [UUID] = []
            hotKeys.onToggleChatPreset = { pressed.append($0) }
            hotKeys.activate()
            try #require(center.entries[HotKeyAction.chatPreset(id: id).defaultsKey]).tap()
            #expect(pressed == [id])
        }

        @Test("E8: with AI off the chord goes back to other apps, and returns with it")
        func aSwitchedOffHotKeyIsUnregistered() throws {
            let mac = try Mac()
            let action = HotKeyAction.chatPreset(id: try mac.save("html comic").id)
            mac.hotKeys.setBinding(chord, for: action)
            let (hotKeys, center) = mac.relaunchedHotKeys()
            var isOn = false
            hotKeys.allowsAction = { $0 != action || isOn }
            hotKeys.activate()
            #expect(center.entries[action.defaultsKey] == nil)
            isOn = true
            hotKeys.applyAllowance()
            #expect(center.entries[action.defaultsKey] != nil)
            #expect(hotKeys.binding(for: action) == chord)
        }

        @Test("E9: deleting a preset frees its hotkey, and a deletion that fails keeps it")
        func aDeletedPresetFreesItsHotKey() throws {
            let mac = try Mac()
            let comic = try mac.save("html comic")
            let reviewer = try mac.save("Reviewer")
            let other = HotKeyBinding.combo(
                KeyShortcut(carbonKeyCode: kVK_F19, carbonModifiers: controlKey | optionKey))
            mac.hotKeys.setBinding(chord, for: .chatPreset(id: comic.id))
            mac.hotKeys.setBinding(other, for: .chatPreset(id: reviewer.id))
            let files = FileManager.default
            let folder = mac.file.deletingLastPathComponent().path
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }
            mac.coordinator.remove(id: comic.id)
            #expect(mac.reports.count == 1)
            #expect(mac.hotKeys.binding(for: .chatPreset(id: comic.id)) == chord)
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
            mac.coordinator.remove(id: comic.id)
            #expect(mac.hotKeys.binding(for: .chatPreset(id: comic.id)) == nil)
            #expect(mac.hotKeys.conflictOwner(of: chord, excluding: .togglePalette) == nil)
            #expect(mac.hotKeys.binding(for: .chatPreset(id: reviewer.id)) == other)
            #expect(mac.relaunchedHotKeys().0.boundChatPresetIDs == [reviewer.id])
        }

        @Test("R5: hotkeys stay while no preset can be read, with AI off or the file damaged")
        func unreadablePresetsKeepTheirHotKeys() throws {
            let mac = try Mac()
            let action = HotKeyAction.chatPreset(id: try mac.save("html comic").id)
            mac.hotKeys.setBinding(chord, for: action)
            mac.isEnabled = false
            mac.coordinator.applyPresence()
            #expect(mac.hotKeys.binding(for: action) == chord)
            mac.isEnabled = true
            try Data("not JSON".utf8).write(to: mac.file)
            mac.presets.load()
            mac.coordinator.applyPresence()
            #expect(mac.hotKeys.binding(for: action) == chord)
        }

        // MARK: Its deep link

        @Test("R7: a preset's link leads back to it and asks first")
        func aPresetHasADeepLinkThatAsks() throws {
            let comic = ChatPreset(name: "html comic", instructions: "Draw.")
            let action = HotKeyAction.chatPreset(id: comic.id)
            let url = try #require(DeepLink.url(forEntryID: comic.entryID, scheme: "bellpull"))
            #expect(url.absoluteString == "bellpull://chat-preset/\(comic.id.uuidString.lowercased())")
            #expect(HotKeyAction(entryID: comic.entryID) == action)
            #expect(action.entryID == comic.entryID)
            #expect(DeepLinkConsentPolicy.requiresConsent(action))
        }
    }
}
