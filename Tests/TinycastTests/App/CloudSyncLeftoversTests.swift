import Foundation
import Testing

@testable import Tinycast

extension AppSuite {
    @MainActor
    @Suite("iCloud Sync leftovers")
    struct CloudSyncLeftoversTests {
        private static let keys = [
            "iCloudSyncEnabled", "iCloudSyncDisabledCategories", "iCloudSyncOptedInCategories"
        ]

        @Test func anUpdateRemovesTheOldSwitchesAndStateAndNothingElse() throws {
            let preferences = try ScratchDefaults("cloud-sync-leftovers")
            let scratch = try ScratchDirectory("cloud-sync-leftovers")
            let defaults = preferences.defaults
            defaults.set(true, forKey: Self.keys[0])
            defaults.set(["notes"], forKey: Self.keys[1])
            defaults.set(["clipboardText"], forKey: Self.keys[2])
            defaults.set("/Synced", forKey: AppSettingsKey.folderSyncFolder.rawValue)
            let state = scratch.url.appending(path: "CloudSync", directoryHint: .isDirectory)
            let other = scratch.url.appending(path: "FolderSync/state.json")
            for file in [state.appending(path: "state.json"), state.appending(path: "Deferred/notes.1"), other] {
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data("{}".utf8).write(to: file)
            }

            CloudSyncLeftovers.remove(from: defaults, applicationSupport: scratch.url)

            for key in Self.keys { #expect(defaults.object(forKey: key) == nil) }
            #expect(!FileManager.default.fileExists(atPath: state.path))
            #expect(defaults.string(forKey: AppSettingsKey.folderSyncFolder.rawValue) == "/Synced")
            #expect(FileManager.default.fileExists(atPath: other.path))
        }

        @Test func aMacWithoutThemIsLeftAsItIs() throws {
            let preferences = try ScratchDefaults("cloud-sync-leftovers")
            let scratch = try ScratchDirectory("cloud-sync-leftovers")
            let missing = scratch.url.appending(path: "Missing", directoryHint: .isDirectory)
            CloudSyncLeftovers.remove(from: preferences.defaults, applicationSupport: missing)
            #expect(!FileManager.default.fileExists(atPath: missing.path))
        }
    }
}
