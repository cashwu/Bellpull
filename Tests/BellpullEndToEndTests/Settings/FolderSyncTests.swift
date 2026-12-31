import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Folder Sync")
    struct FolderSyncTests {
        /// Any pane every Mac has, listed under a launcher category these tests switch off.
        private static let pane = "com.apple.Displays-Settings.extension"
        private static let emoji = "Search Emoji & Symbols"

        @Test(arguments: Launch.palettes)
        func aChangedPreferenceReachesTheFolder(_ layout: Launch) async throws {
            try await EndToEnd.run(
                layout,
                saved: { home in
                    [
                        "folderSyncFolder": SyncedMac.folder(in: home).path, "emojiSkinTone": "light",
                        "launcherAliases": [Self.pane: "screens"],
                        "hiddenLauncherKinds": ["systemSettings"]
                    ]
                }, prepare: SyncedMac.makeFolder
            ) { desktop in
                let synced = SyncedMac.folder(in: desktop.home)
                try await waitFor { item("settings", "emoji.skinTone", in: synced) != nil }
                let first = try #require(item("settings", "emoji.skinTone", in: synced))
                #expect(first.kind == "baseline" && first.content.contains("light"))
                let alias = try #require(item("aliases", Self.pane, in: synced))
                #expect(alias.content == #""screens""#)

                // Changed while it isn't running, as the only control for it is in Settings' process.
                try await quit(desktop)
                try #require(EndToEnd.save(["emojiSkinTone": "dark"]))
                try desktop.relaunch()
                try await waitFor { item("settings", "emoji.skinTone", in: synced)?.kind == "edit" }
                #expect(item("settings", "emoji.skinTone", in: synced)?.content.contains("dark") == true)
            }
        }

        @Test(
            "E65: what an earlier version's settings file left is not applied", arguments: Launch.palettes)
        func anOldSettingsFileIsLeftAlone(_ layout: Launch) async throws {
            let bytes = Data(#"{"emoji":{"enabled":false,"skinTone":"dark"}}"#.utf8)
            let waiting = Data(
                #"{"systemSettings.panes":{"\#(Self.pane)":{"alias":"old","showInLauncher":true}}}"#.utf8)
            try await EndToEnd.run(
                layout,
                saved: { home in
                    [
                        "folderSyncFolder": SyncedMac.folder(in: home).path, "settingsFileEnabled": true,
                        "emojiEnabled": true, "emojiSkinTone": "light", "launcherWaitingRecords": waiting
                    ]
                },
                prepare: { support in
                    try SyncedMac.makeFolder(support)
                    let file = settingsFile(in: home(of: support))
                    try FileManager.default.createDirectory(
                        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try bytes.write(to: file)
                }
            ) { desktop in
                let file = settingsFile(in: desktop.home)
                let synced = SyncedMac.folder(in: desktop.home)
                // Without this, preferences the app never saw would pass for ones it kept.
                try await waitFor { item("settings", "emoji.skinTone", in: synced) != nil }
                #expect(item("settings", "emoji.skinTone", in: synced)?.content.contains("light") == true)
                #expect(item("settings", "emoji.enabled", in: synced)?.content.contains("true") == true)
                #expect(item("aliases", Self.pane, in: synced) == nil)
                try desktop.find(Self.emoji)
                #expect(EndToEnd.savedPreference("launcherWaitingRecords") as? Data == waiting)
                #expect(try Data(contentsOf: file) == bytes)

                // Syncing stops, and the file is still left alone.
                try await quit(desktop)
                try #require(EndToEnd.save(["folderSyncFolder": nil]))
                try desktop.relaunch()
                try desktop.launch(Self.emoji)
                try desktop.search("emoji").requireText("")
                // Longer than a write of what changed would take.
                try await Task.sleep(for: .seconds(2))
                #expect(EndToEnd.savedPreference("emojiSkinTone") as? String == "light")
                #expect(EndToEnd.savedPreference("launcherWaitingRecords") as? Data == waiting)
                #expect((EndToEnd.savedPreference("launcherAliases") as? [String: String])?[Self.pane] == nil)
                #expect(try Data(contentsOf: file) == bytes)
            }
        }

        // MARK: Files

        private func settingsFile(in home: URL) -> URL {
            home.appending(path: ".config/tinycast-dev.e2e/settings.json")
        }

        private func home(of support: URL) -> URL {
            support.appending(path: "../../..", directoryHint: .isDirectory).standardizedFileURL
        }

        /// What the only Mac in the folder published of an item.
        private func item(
            _ source: String, _ key: String, in folder: URL
        ) -> (kind: String, content: String)? {
            let files = folder.appending(path: EndToEnd.bundleID, directoryHint: .isDirectory)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: files.path)) ?? []
            guard let name = names.first(where: { $0.hasSuffix(".json") }),
                let data = try? Data(contentsOf: files.appending(path: name)),
                let document = try? JSONDecoder().decode(Document.self, from: data),
                let item = document.items.first(where: { $0.source == source && $0.key == key }),
                let payload = item.payload
            else { return nil }
            return (item.stamp.kind, String(decoding: payload, as: UTF8.self))
        }

        private struct Document: Decodable {
            struct Item: Decodable {
                struct Stamp: Decodable { let kind: String }
                let source: String
                let key: String
                let stamp: Stamp
                let payload: Data?
            }
            let items: [Item]
        }

        // MARK: Waiting

        /// A preference written while the app still runs could be written over.
        private func quit(_ desktop: Desktop) async throws {
            desktop.app.terminate()
            try await waitFor {
                NSRunningApplication.runningApplications(withBundleIdentifier: EndToEnd.bundleID).isEmpty
            }
        }

        private func waitFor(
            _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
        ) async throws {
            let deadline = ContinuousClock.now + .seconds(15)
            while !condition() && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
            }
            try #require(condition(), sourceLocation: sourceLocation)
        }
    }
}
