import Foundation
import Testing

@testable import Bellpull

extension FolderSyncSuite {
    /// The hotkeys of chat presets. The example numbers are that design's.
    @MainActor
    @Suite("Folder sync of chat preset hotkeys")
    struct FolderSyncChatPresetHotKeyTests {
        private let comic = ChatPreset(
            name: "html comic", instructions: "Draw it as a comic.", createdAt: FolderSyncMac.day)

        @Test("E13: a preset's hotkey reaches the other Macs, and goes with the preset")
        func aHotKeyFollowsItsPreset() async throws {
            let macs = try await joined()
            macs.at(10)
            bind(1, on: macs.a)
            try await macs.settle()
            for mac in macs.all { #expect(hotKey(on: mac) == FolderSyncMac.command(1)) }

            macs.at(11)
            try macs.a.deletePreset(comic)
            try await macs.settle()
            for mac in macs.all {
                #expect(mac.presets.presets.isEmpty)
                #expect(hotKey(on: mac) == nil)
                #expect(mac.hotKeys.boundChatPresetIDs.isEmpty)
            }
        }

        @Test("E14: a hotkey from before AI was off never replaces a newer one")
        func aHotKeyFromBeforeAIWasOffGivesWay() async throws {
            let macs = try await relaunchedWithAIOff()
            macs.a.at(11)
            try await switchAIOn(macs.a)
            await macs.a.sync()
            macs.a.at(11, 5)
            bind(2, on: macs.a)
            await macs.a.sync()

            macs.b.at(12)
            await macs.b.sync()
            try await switchAIOn(macs.b)
            macs.at(13)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] { #expect(hotKey(on: mac) == FolderSyncMac.command(2)) }

            // Back for good, it is the user's to change again.
            macs.at(14)
            bind(nil, on: macs.b)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] { #expect(hotKey(on: mac) == nil) }
        }

        @Test("E15: syncing while AI is off deletes no hotkey")
        func syncingWithAIOffKeepsTheHotKey() async throws {
            let macs = try await relaunchedWithAIOff()
            let pair = [macs.a, macs.b]
            macs.at(11)
            for mac in pair { await mac.sync() }
            for mac in pair {
                let item = try macs.shared.document(of: mac).items.first {
                    $0.source == .hotKeys && $0.key == comic.entryID
                }
                #expect(item?.payload == SyncPayload.encode(FolderSyncMac.command(1)))
            }
            macs.at(12)
            for mac in pair { try await switchAIOn(mac) }
            try await macs.settle(pair)
            for mac in pair { #expect(hotKey(on: mac) == FolderSyncMac.command(1)) }
        }

        @Test("R9: a hotkey a Mac joined with while AI was off is no edit once AI is on")
        func aHotKeyJoinedWithAIOffGivesWay() async throws {
            let macs = try await joined(hotKey: 1)
            for mac in macs.all { await mac.leave() }
            try FileManager.default.removeItem(at: macs.shared.files)
            macs.b.isAIEnabled = false
            await macs.b.relaunch()
            macs.b.at(10)
            await macs.b.sync()
            macs.a.at(11)
            await macs.a.sync()
            macs.a.at(11, 5)
            bind(2, on: macs.a)
            await macs.a.sync()

            macs.b.at(12)
            try await switchAIOn(macs.b)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] { #expect(hotKey(on: mac) == FolderSyncMac.command(2)) }
        }

        @Test("E16: a hotkey waiting for AI gives way to the item another Mac moved it to")
        func aWaitingHotKeyGivesWay() async throws {
            let macs = try await joined(hotKey: 1)
            let jira = try macs.a.addLink("Jira")
            try await macs.settle()
            macs.b.isAIEnabled = false
            await macs.b.relaunch()
            macs.at(10)
            bind(nil, on: macs.a)
            macs.a.bind(jira, to: 1)
            try await macs.settle()
            #expect(macs.b.hotKey(jira) == FolderSyncMac.command(1))
            #expect(macs.b.hotKeySource?.conflicts == [])
            #expect(hotKey(on: macs.b) == nil)

            macs.at(11)
            try await switchAIOn(macs.b)
            try await macs.settle()
            for mac in macs.all {
                #expect(mac.hotKey(jira) == FolderSyncMac.command(1))
                #expect(hotKey(on: mac) == nil)
                #expect(mac.hotKeySource?.conflicts == [])
            }
        }

        @Test("R8: a hotkey an older version passed over is taken once it is updated")
        func anUpdatedMacTakesTheHotKey() async throws {
            let macs = try await joined()
            macs.b.wrap = { $0.id == .hotKeys ? OlderSource($0) : $0 }
            await macs.b.relaunch()
            macs.at(10)
            bind(1, on: macs.a)
            try await macs.settle()
            #expect(hotKey(on: macs.b) == nil)

            macs.b.wrap = { $0 }
            await macs.b.relaunch()
            macs.at(11)
            try await macs.settle()
            for mac in macs.all { #expect(hotKey(on: mac) == FolderSyncMac.command(1)) }
        }

        // MARK: Setup

        private func bind(_ digit: Int?, on mac: FolderSyncMac) {
            mac.hotKeys.setBinding(digit.map(FolderSyncMac.command), for: .chatPreset(id: comic.id))
        }

        private func hotKey(on mac: FolderSyncMac) -> HotKeyBinding? {
            mac.hotKeys.binding(for: .chatPreset(id: comic.id))
        }

        /// Every Mac has the preset, and `hotKey` for it.
        private func joined(hotKey digit: Int? = nil) async throws -> ThreeMacs {
            let macs = try await ThreeMacs.joined(syncsSettings: true) { macs in
                try macs.a.presets.add(comic)
                bind(digit, on: macs.a)
            }
            for mac in macs.all {
                try #require(mac.presets.presets == [comic])
                try #require(hotKey(on: mac) == digit.map(FolderSyncMac.command))
            }
            return macs
        }

        /// A and B have ⌘1 and were started again after AI was switched off.
        private func relaunchedWithAIOff() async throws -> ThreeMacs {
            let macs = try await joined(hotKey: 1)
            macs.at(10)
            for mac in [macs.a, macs.b] { mac.isAIEnabled = false }
            for mac in [macs.a, macs.b] {
                await mac.relaunch()
                try #require(!mac.isAIEnabled && mac.presets.presets.isEmpty)
            }
            return macs
        }

        /// A Mac reads its presets once the change of its AI switch is observed. The switch syncs too.
        private func switchAIOn(_ mac: FolderSyncMac) async throws {
            mac.isAIEnabled = true
            let deadline = ContinuousClock.now + .seconds(10)
            while mac.presets.presets.isEmpty, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(mac.presets.presets == [comic])
        }
    }

    /// The hotkey source of a version whose presets had none.
    @MainActor
    private final class OlderSource: FolderSyncSource {
        private let source: any FolderSyncSource
        let id = FolderSyncSourceID.hotKeys
        var clearsOtherItems: Bool { source.clearsOtherItems }
        var isWidened: Bool { source.isWidened }

        init(_ source: any FolderSyncSource) { self.source = source }

        private static func isKnown(_ key: String) -> Bool { !key.hasPrefix(ChatPreset.entryIDPrefix) }

        func observe() { source.observe() }
        func refreshOwners() { source.refreshOwners() }
        func leftoverKeys() -> Set<String> { source.leftoverKeys().filter(Self.isKnown) }
        func snapshot() async -> [String: Data]? {
            await source.snapshot()?.filter { Self.isKnown($0.key) }
        }
        func canHold(_ key: String) -> Bool { Self.isKnown(key) && source.canHold(key) }
        func ownerKind(of key: String) -> FolderSyncOwners.Kind? {
            Self.isKnown(key) ? source.ownerKind(of: key) : nil
        }
        func apply(_ winners: [FolderSyncItem], pending: Set<String>) async -> Set<String> {
            await source.apply(winners.filter { Self.isKnown($0.key) }, pending: pending)
        }
    }
}
