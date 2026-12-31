import Foundation
import Testing

@testable import Tinycast

extension FolderSyncSuite {
    /// What `AppCore` puts together to sync preferences.
    @Suite("In the app")
    @MainActor
    struct FolderSyncWiringTests {
        private let app = "com.example.app"

        @Test("R28: a settings pane is still here while the launcher's category for them is off")
        func aPaneInACategoryThatIsOffIsStillHere() async throws {
            let mac = try await FolderSyncMac("A", in: SharedFolder())
            let scratch = try ScratchDirectory("folder-sync-index")
            let index = AppIndex(
                ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
                aliases: mac.aliases)
            mac.settings.searchScopes = [scratch.url.path]
            mac.visibility.setKindEnabled(false, for: .systemSettings)
            index.start(settings: mac.settings)
            await index.refresh()
            let pane = try #require(index.apps.first { $0.kind == .systemSettings })
            let bundleID = try #require(pane.bundleID)
            #expect(!mac.visibility.isVisible(pane))

            let owners = FolderSyncOwners(
                quicklinks: mac.quicklinks, quickActions: mac.quickActions, chatPresets: mac.presets,
                settingsItems: .init(
                    layouts: mac.layouts, rooms: mac.rooms, sizes: mac.sizes, appIndex: index))
            #expect(owners.contains(entry: bundleID))
            #expect(owners.contains(.settingsPane(bundleID: bundleID)))
            #expect(owners.contains(.app(bundleID: "com.apple.finder")))
            #expect(!owners.contains(.app(bundleID: app)))
        }

        @Test("R28: clearing the hotkeys of apps that are gone tells which")
        func clearingHotkeysTellsWhich() async throws {
            let mac = try await FolderSyncMac("A", in: SharedFolder())
            mac.bind(app: app, to: 1)
            mac.bind(app: "com.example.mail", to: 2)
            #expect(mac.hotKeys.removeAppBindings { $0 == app } == [app])
            #expect(mac.hotKeys.boundBundleIDs == ["com.example.mail"])
            #expect(mac.hotKeys.removeAppBindings { $0 == app }.isEmpty)
        }
    }
}
