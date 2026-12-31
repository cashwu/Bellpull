import Carbon.HIToolbox
import Foundation
import Testing

@testable import Bellpull

extension LauncherSuite {
    /// Setting a hotkey from the actions menu. The example numbers are the design's.
    @MainActor
    @Suite("Entry Hotkeys")
    struct EntryHotKeyCoordinatorTests {
        private let preferences: ScratchDefaults
        private let scratch: ScratchDirectory
        private let hotKeys: HotKeyManager
        private let index: AppIndex
        private let history = CommandCatalog.makeEntry(.calculatorHistory)
        private let chord = HotKeyBinding.combo(
            KeyShortcut(carbonKeyCode: kVK_F18, carbonModifiers: controlKey | optionKey))

        init() throws {
            preferences = try ScratchDefaults("entry-hotkeys")
            (hotKeys, _) = HotKeysSuite.HotKeyDispatchTests.manager(on: preferences.defaults)
            hotKeys.activate()
            scratch = try ScratchDirectory("entry-hotkeys")
            index = AppIndex(
                ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
                aliases: AliasStore(defaults: preferences.defaults))
        }

        private func coordinator(
            warn: @escaping (_ message: String) -> Void = { _ in },
            record: @escaping EntryHotKeyCoordinator.Record = { _, _, _ in }
        ) -> EntryHotKeyCoordinator {
            EntryHotKeyCoordinator(hotKeys: hotKeys, appIndex: index, record: record, warn: warn)
        }

        private func entry(_ id: String, _ kind: AppEntry.Kind, bundleID: String? = nil) -> AppEntry {
            AppEntry(
                id: id, name: id, url: URL(filePath: "/tmp/sample"), bundleID: bundleID, kind: kind)
        }

        @Test("E1, E2, E3: the action names what it does and reports each change")
        func theActionFollowsTheHotKey() async throws {
            let action = try #require(history.hotKeyAction)
            var asked: [String] = []
            let coordinator = coordinator(record: { name, asking, _ in
                asked.append(name)
                #expect(asking == action)
                hotKeys.setBinding(asked.count == 1 ? chord : nil, for: asking)
            })
            #expect(coordinator.actionTitle(for: history) == "Add Hotkey…")
            #expect(await coordinator.editHotKey(of: history))
            #expect(hotKeys.binding(for: action) == chord)
            #expect(coordinator.actionTitle(for: history) == "Edit Hotkey…")
            #expect(await coordinator.editHotKey(of: history))
            #expect(coordinator.actionTitle(for: history) == "Add Hotkey…")
            #expect(asked == [history.name, history.name])
        }

        @Test("E4: a recording that changed nothing reports nothing")
        func anUnchangedHotKeyReportsNothing() async throws {
            hotKeys.setBinding(chord, for: try #require(history.hotKeyAction))
            #expect(await coordinator().editHotKey(of: history) == false)
            #expect(coordinator().actionTitle(for: history) == "Edit Hotkey…")
        }

        @Test("E7: every kind Settings can bind has the action")
        func everyBindableKindHasTheAction() throws {
            let link = Quicklink(name: "Wiki", link: "https://example.com")
            let window = try #require(WindowCommandCatalog.command(id: .leftHalf))
            let entries = [
                entry("/Applications/Sample.app", .application, bundleID: "com.example.sample"),
                entry("pane", .systemSettings, bundleID: "com.example.pane"),
                entry(SystemActionCatalog.action(id: .lockScreen).entryID, .systemAction),
                entry(window.entryID, .windowCommand), AppEntry(link),
                entry(StoredSnippet.entryIDPrefix + "/tmp/greeting.md", .snippet),
                entry("raycast-extension:hello/greet", .raycastCommand),
                AppEntry(ChatPreset(name: "html comic", instructions: "Draw."))
            ]
            for entry in entries {
                #expect(coordinator().actionTitle(for: entry) == "Add Hotkey…", "\(entry.kind)")
            }
        }

        @Test("E8: rows no hotkey can run have no action")
        func rowsWithoutAHotKeyHaveNoAction() async {
            let entries = [
                entry("meeting", .meeting),
                entry("/Applications/Unnamed.app", .application), CommandCatalog.makeEntry(.quit),
                CommandCatalog.makeEntry(.openInBrowser)
            ]
            for entry in entries {
                #expect(coordinator().actionTitle(for: entry) == nil, "\(entry.id)")
                #expect(await coordinator(record: { _, _, _ in Issue.record("asked") }).editHotKey(of: entry) == false)
            }
            #expect(coordinator().actionTitle(for: history) != nil)
            hotKeys.allowsAction = { _ in false }
            #expect(coordinator().actionTitle(for: history) == nil)
        }

        @Test("E9: a recording outlives a row that was never listed, but not a switched-off feature")
        func anUnlistedRowStaysAvailable() async {
            var allows = true
            hotKeys.allowsAction = { _ in allows }
            _ = await coordinator(record: { _, _, isAvailable in
                #expect(isAvailable())
                allows = false
                #expect(!isAvailable())
            }).editHotKey(of: history)
        }

        @Test("E11: only a modifier-only hotkey without the grant warns")
        func aModifierOnlyHotKeyWarnsWithoutTheGrant() async throws {
            var warnings: [String] = []
            func save(_ binding: HotKeyBinding?) async -> Bool {
                await coordinator(
                    warn: { warnings.append($0) }, record: { _, action, _ in hotKeys.setBinding(binding, for: action) }
                ).editHotKey(of: history)
            }
            #expect(await save(chord))
            #expect(warnings.isEmpty)
            #expect(await save(.doubleTap(.option)))
            #expect(warnings == ["Check “\(Permissions.appControlName)” for modifier-only shortcuts."])
            #expect(await save(nil))
            #expect(warnings.count == 1)
        }
    }
}
