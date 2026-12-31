import AppKit
import Carbon.HIToolbox
import Testing

@testable import Bellpull

extension LauncherSuite {
    /// The hotkey dialog's own keys. The panel is never ordered in, so it takes no keyboard focus.
    @MainActor
    @Suite("Hotkey Dialog")
    final class HotKeyDialogTests {
        private let preferences: ScratchDefaults
        private let hotKeys: HotKeyManager
        private let center: FakeHotKeyCenter
        private let scratch: ScratchDirectory
        private let index: AppIndex
        private let action = HotKeyAction.command(.calculatorHistory)
        private let other = HotKeyAction.command(.searchEmoji)
        private let chord = KeyShortcut(carbonKeyCode: kVK_F18, carbonModifiers: controlKey | optionKey)
        private let free = KeyShortcut(carbonKeyCode: kVK_F17, carbonModifiers: controlKey | optionKey)
        private var panel: DialogPanel?
        private var isPresented = false

        init() throws {
            preferences = try ScratchDefaults("hotkey-dialog")
            (hotKeys, center) = HotKeysSuite.HotKeyDispatchTests.manager(on: preferences.defaults)
            hotKeys.activate()
            scratch = try ScratchDirectory("hotkey-dialog")
            index = AppIndex(
                ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
                aliases: AliasStore(defaults: preferences.defaults))
        }

        /// Opens the dialog as becoming key would, runs `steps`, then waits for it to close.
        private func record(
            _ entry: AppEntry? = nil, _ steps: @MainActor (DialogPanel) async throws -> Void
        ) async throws {
            let dialogs = DialogController(
                settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
                onPresentationChanged: { [weak self] in self?.isPresented = $0 },
                orderPanel: { [weak self] in self?.panel = $0 })
            let coordinator = EntryHotKeyCoordinator(
                hotKeys: hotKeys, appIndex: index,
                record: { [hotKeys] in
                    await dialogs.recordHotKey(name: $0, action: $1, hotKeys: hotKeys, isAvailable: $2)
                }, warn: { _ in })
            let entry = entry ?? CommandCatalog.makeEntry(.calculatorHistory)
            let dialog = Task { _ = await coordinator.editHotKey(of: entry) }
            defer { dialog.cancel() }
            while self.panel == nil { await Task.yield() }
            let panel = try #require(self.panel)
            dialogs.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification, object: panel))
            try await steps(panel)
            // Bounded: a dialog that never closes fails here rather than hanging the run.
            for _ in 0..<200 where isPresented { try await Task.sleep(for: .milliseconds(10)) }
            try #require(!isPresented)
            await dialog.value
            #expect(hotKeys.recordingAction == nil)
            #expect(!center.isPaused)
        }

        private func press(_ key: Int, _ flags: NSEvent.ModifierFlags = []) throws {
            NSApp.sendEvent(
                try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                        context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                        keyCode: UInt16(key))))
        }

        /// Long enough for a close to have happened, for the tests that say none does.
        private func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }

        @Test("E1: a free combination is saved, registered and closes the dialog")
        func aFreeCombinationIsSaved() async throws {
            try await record { [self] _ in
                #expect(hotKeys.recordingAction == action)
                #expect(center.isPaused)
                try press(kVK_F18, [.control, .option])
            }
            #expect(hotKeys.binding(for: action) == .combo(chord))
            #expect(center.entries[action.defaultsKey]?.shortcut == chord)
        }

        @Test("E3: Delete removes the hotkey")
        func deleteRemovesTheHotKey() async throws {
            hotKeys.setBinding(.combo(chord), for: action)
            try await record { [self] _ in try press(kVK_Delete) }
            #expect(hotKeys.binding(for: action) == nil)
        }

        @Test("E4: Escape keeps the hotkey")
        func escapeKeepsTheHotKey() async throws {
            hotKeys.setBinding(.combo(chord), for: action)
            try await record { [self] _ in try press(kVK_Escape) }
            #expect(hotKeys.binding(for: action) == .combo(chord))
            #expect(center.entries[action.defaultsKey]?.shortcut == chord)
        }

        @Test("E5: a plain key neither saves nor closes", arguments: [kVK_Return, kVK_Space, kVK_ANSI_A])
        func aPlainKeyDoesNothing(_ key: Int) async throws {
            try await record { [self] _ in
                try press(key)
                try await settle()
                #expect(isPresented)
                #expect(hotKeys.recordingAction == action)
                #expect(hotKeys.binding(for: action) == nil)
                try press(kVK_Escape)
            }
        }

        @Test("E6: a taken combination names its owner and waits for another")
        func aTakenCombinationIsRefused() async throws {
            hotKeys.setBinding(.combo(chord), for: other)
            try await record { [self] _ in
                try press(kVK_F18, [.control, .option])
                try await settle()
                #expect(isPresented)
                let prompt = ShortcutRecorderPopover.state(of: hotKeys.capture)
                #expect(prompt.label == CommandID.searchEmoji.name)
                #expect(hotKeys.binding(for: action) == nil)
                try press(kVK_F17, [.control, .option])
            }
            #expect(hotKeys.binding(for: action) == .combo(free))
            #expect(hotKeys.binding(for: other) == .combo(chord))
        }

        @Test("E2: the dialog shows the current hotkey until a key is held")
        func theDialogShowsTheCurrentHotKey() throws {
            let state = HotKeyRecordState(action: action, hotKeys: hotKeys, isAvailable: { true })
            #expect(state.prompt.isExample)
            hotKeys.setBinding(.combo(chord), for: action)
            #expect(!state.prompt.isExample)
            #expect(state.prompt.caps == HotKeyBinding.combo(chord).recorderKeycaps)
        }

        /// Only the index changes, as when a synced or Finder deletion finds no hotkey to clear.
        @Test("E9: an item deleted while recording closes the dialog and gets no hotkey")
        func aDeletedItemClosesTheDialog() async throws {
            let link = Quicklink(name: "Wiki", link: "https://example.com")
            let kept = Quicklink(name: "Docs", link: "https://example.org")
            index.setQuicklinks([link, kept])
            try await record(AppEntry(link)) { [self] _ in
                index.setQuicklinks([link])
                try await settle()
                #expect(isPresented)
                index.setQuicklinks([kept])
                try await settle()
                #expect(!isPresented)
                try press(kVK_F18, [.control, .option])
            }
            #expect(hotKeys.binding(for: .quicklink(id: link.id)) == nil)
        }

        @Test("E9: a deletion that ends the recording itself also closes the dialog")
        func endingTheRecordingClosesTheDialog() async throws {
            try await record { [self] _ in hotKeys.recordingAction = nil }
            #expect(hotKeys.binding(for: action) == nil)
        }

        @Test("E10: losing key closes the dialog and stops recording")
        func losingKeyStopsRecording() async throws {
            hotKeys.setBinding(.combo(chord), for: action)
            try await record { panel in
                panel.delegate?.windowDidResignKey?(
                    Notification(name: NSWindow.didResignKeyNotification, object: panel))
            }
            #expect(hotKeys.binding(for: action) == .combo(chord))
        }
    }
}
