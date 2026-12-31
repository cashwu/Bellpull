import Foundation
import Testing

@testable import Tinycast

extension FolderSyncSuite {
    /// Chat presets called from the launcher. The example numbers are that design's.
    @MainActor
    @Suite("Folder sync of chat presets")
    struct FolderSyncChatPresetTests {
        @Test("E20: where a preset opens reaches the other Macs, and unset it isn't in the folder")
        func whereAPresetOpensSyncs() async throws {
            let macs = try await ThreeMacs.joined { macs in
                try macs.a.presets.add(ChatPreset(name: "html comic", instructions: "Draw it as a comic."))
            }
            let unset = try #require(macs.shared.document(of: macs.a).items.first?.payload)
            #expect(!String(decoding: unset, as: UTF8.self).contains("opensIn"))
            #expect(macs.b.presets.presets.map(\.opensIn) == [nil])

            var comic = try #require(macs.a.presets.presets.first)
            for surface in [ChatPreset.Surface.quickAI, .window] {
                macs.at(surface == .quickAI ? 10 : 11)
                comic.opensIn = surface
                try macs.a.presets.update(comic)
                try await macs.settle()
                let expected = surface == .quickAI ? surface : nil
                for mac in macs.all { #expect(mac.presets.presets.map(\.opensIn) == [expected]) }
            }
        }

        @Test("E15: a preset's alias reaches the other Macs, and goes with the preset")
        func anAliasFollowsItsPreset() async throws {
            let macs = try await joined()
            macs.at(10)
            macs.a.aliases.setAlias("comic", for: comic.entryID)
            try await macs.settle()
            for mac in macs.all { #expect(mac.aliases.aliases == [comic.entryID: "comic"]) }

            macs.at(11)
            try macs.a.deletePreset(comic)
            try await macs.settle()
            for mac in macs.all {
                #expect(mac.presets.presets.isEmpty)
                #expect(mac.aliases.aliases.isEmpty)
            }
        }

        @Test("R18: a preset changed after another Mac deleted it comes back with its alias")
        func aRestoredPresetHasItsAlias() async throws {
            let macs = try await joined(alias: "comic")
            try macs.b.goOffline()
            macs.a.at(10, 5)
            try macs.a.deletePreset(comic)
            await macs.a.sync()
            macs.b.at(10, 10)
            var edited = comic
            edited.instructions = "Draw it as a manga."
            try macs.b.presets.update(edited)
            await macs.b.sync()
            try macs.b.goOnline()
            macs.at(11)
            try await macs.settle()
            for mac in macs.all {
                #expect(mac.presets.presets == [edited])
                #expect(mac.aliases.aliases == [comic.entryID: "comic"])
            }
        }

        @Test("E16: an alias from before AI was off never replaces a newer one")
        func anAliasFromBeforeAIWasOffGivesWay() async throws {
            let macs = try await relaunchedWithAIOff()
            macs.a.at(11)
            try await switchAIOn(macs.a)
            await macs.a.sync()
            macs.a.at(11, 5)
            macs.a.aliases.setAlias("html", for: comic.entryID)
            await macs.a.sync()

            macs.b.at(12)
            await macs.b.sync()
            #expect(macs.b.isAIEnabled)
            try await waitForPreset(on: macs.b)
            macs.at(13)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] {
                #expect(mac.isAIEnabled)
                #expect(mac.aliases.aliases == [comic.entryID: "html"])
            }

            // Back for good, it is the user's to change again.
            macs.at(14)
            macs.b.aliases.setAlias("", for: comic.entryID)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] { #expect(mac.aliases.aliases.isEmpty) }
        }

        @Test("E17: syncing while AI is off deletes no alias")
        func syncingWithAIOffKeepsTheAlias() async throws {
            let macs = try await relaunchedWithAIOff()
            let pair = [macs.a, macs.b]
            macs.at(11)
            for mac in pair { await mac.sync() }
            for mac in pair {
                let item = try macs.shared.document(of: mac).items.first {
                    $0.source == .aliases && $0.key == comic.entryID
                }
                #expect(item?.payload == SyncPayload.encode("comic"))
            }

            // By date, as a second write could put back what the first one changed.
            func stateDates() throws -> [Date] {
                try pair.map { mac in
                    let attributes = try FileManager.default.attributesOfItem(atPath: mac.stateFile.path)
                    return try #require(attributes[.modificationDate] as? Date)
                }
            }
            let written = try stateDates()
            macs.at(11, 5)
            for mac in pair { await mac.sync() }
            #expect(try stateDates() == written)

            macs.at(12)
            for mac in pair { try await switchAIOn(mac) }
            try await macs.settle(pair)
            for mac in pair { #expect(mac.aliases.aliases == [comic.entryID: "comic"]) }
        }

        @Test("R19: an alias a Mac joined with while AI was off is no edit once AI is on")
        func anAliasJoinedWithAIOffGivesWay() async throws {
            let macs = try await leftWithAIOff()
            macs.b.at(10)
            await macs.b.sync()
            try await macs.settle([macs.b])
            macs.a.at(11)
            await macs.a.sync()
            macs.a.at(11, 5)
            macs.a.aliases.setAlias("html", for: comic.entryID)
            await macs.a.sync()

            macs.b.at(12)
            try await switchAIOn(macs.b)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] { #expect(mac.aliases.aliases == [comic.entryID: "html"]) }
        }

        @Test("R19: an alias a backup brings while AI is off is no edit once AI is on")
        func anAliasImportedWithAIOffGivesWay() async throws {
            let macs = try await relaunchedWithAIOff(alias: "")
            macs.b.at(11)
            macs.b.aliases.replace([comic.entryID: "comic"])
            await macs.b.sync()
            macs.a.at(11, 5)
            try await switchAIOn(macs.a)
            macs.a.aliases.setAlias("html", for: comic.entryID)
            await macs.a.sync()

            macs.b.at(12)
            try await switchAIOn(macs.b)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] { #expect(mac.aliases.aliases == [comic.entryID: "html"]) }
        }

        @Test("R19: AI switched on while the folder is read makes no edit of an old alias")
        func anAliasThatReturnsWhileTheFolderIsReadGivesWay() async throws {
            let macs = try await leftWithAIOff()
            macs.a.at(10)
            await macs.a.sync()
            macs.a.aliases.setAlias("html", for: comic.entryID)
            await macs.a.sync()

            // The last source read before the folder is.
            macs.b.wrap = { source in
                guard source.id == .hotKeys else { return source }
                let editing = EditingSource(source)
                editing.afterSnapshot[0] = {
                    macs.b.isAIEnabled = true
                    macs.b.presets.load()
                    try #require(macs.b.presets.presets == [comic])
                }
                return editing
            }
            macs.b.at(11)
            try await macs.settle([macs.a, macs.b])
            for mac in [macs.a, macs.b] { #expect(mac.aliases.aliases == [comic.entryID: "html"]) }
        }

        @Test("R19: a preset file that can't be read holds back only the aliases of presets")
        func anUnreadableFileDeletesNoAlias() async throws {
            let macs = try await joined(alias: "comic")
            let jira = FolderSyncMac.entryID(try macs.a.addLink("Jira"))
            try await macs.settle()
            let file = try Data(contentsOf: macs.b.presetFile)
            try Data("{".utf8).write(to: macs.b.presetFile)
            await macs.b.relaunch()
            #expect(!macs.b.presets.isAvailable)
            macs.b.at(10)
            await macs.b.sync()

            macs.a.at(11)
            macs.a.aliases.setAlias("html", for: comic.entryID)
            macs.a.aliases.setAlias("j", for: jira)
            await macs.a.sync()
            macs.b.at(12)
            await macs.b.sync()
            #expect(macs.b.aliases.aliases == [comic.entryID: "comic", jira: "j"])

            try file.write(to: macs.b.presetFile)
            await macs.b.relaunch()
            macs.at(13)
            try await macs.settle()
            for mac in macs.all { #expect(mac.aliases.aliases == [comic.entryID: "html", jira: "j"]) }
        }

        private let comic = ChatPreset(
            name: "html comic", instructions: "Draw it as a comic.", createdAt: FolderSyncMac.day)

        /// Every Mac has the preset, and `alias` for it.
        private func joined(alias: String = "") async throws -> ThreeMacs {
            let macs = try await ThreeMacs.joined(syncsSettings: true) { macs in
                try macs.a.presets.add(comic)
                macs.a.aliases.setAlias(alias, for: comic.entryID)
            }
            for mac in macs.all {
                try #require(mac.presets.presets == [comic])
                try #require(mac.aliases.alias(for: comic.entryID) ?? "" == alias)
            }
            return macs
        }

        /// A and B have the alias and were started again after AI was switched off.
        private func relaunchedWithAIOff(alias: String = "comic") async throws -> ThreeMacs {
            let macs = try await joined(alias: alias)
            macs.at(10)
            macs.a.isAIEnabled = false
            try await macs.settle()
            for mac in [macs.a, macs.b] {
                await mac.relaunch()
                try #require(!mac.isAIEnabled && mac.presets.presets.isEmpty)
            }
            return macs
        }

        /// Every Mac has the alias "comic" and left the folder, now empty; B was started again with AI off.
        private func leftWithAIOff() async throws -> ThreeMacs {
            let macs = try await joined(alias: "comic")
            for mac in macs.all { await mac.leave() }
            try FileManager.default.removeItem(at: macs.shared.files)
            macs.b.isAIEnabled = false
            await macs.b.relaunch()
            try #require(macs.b.presets.presets.isEmpty)
            return macs
        }

        private func switchAIOn(_ mac: FolderSyncMac) async throws {
            mac.isAIEnabled = true
            try await waitForPreset(on: mac)
        }

        /// A Mac reads its presets once the change of its AI switch is observed.
        private func waitForPreset(on mac: FolderSyncMac) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while mac.presets.presets.isEmpty, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(mac.presets.presets == [comic])
        }
    }
}
