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
    }
}
