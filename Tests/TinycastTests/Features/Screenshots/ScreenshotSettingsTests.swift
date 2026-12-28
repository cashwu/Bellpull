import Foundation
import SwiftUI
import Testing

@testable import Tinycast

extension ScreenshotSuite {
    @Suite("Settings")
    @MainActor
    struct ScreenshotSettingsTests {
        private let scratch: ScratchDirectory
        private let preferences: ScratchDefaults
        private let settings: AppSettings
        private let a: ScreenshotFolder

        init() throws {
            scratch = try ScratchDirectory("screenshots")
            preferences = try ScratchDefaults("screenshots")
            settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            a = try .sample(at: scratch.url.appending(path: "A", directoryHint: .isDirectory))
        }

        @Test("R21, R23: off with no folders until the user chooses, then kept")
        func stored() {
            #expect(!settings.screenshotsEnabled)
            #expect(settings.screenshotFolders == [])
            settings.screenshotsEnabled = true
            settings.screenshotFolders = ["~/Pictures/Shots"]
            let relaunched = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            #expect(relaunched.screenshotsEnabled)
            #expect(relaunched.screenshotFolders == ["~/Pictures/Shots"])
        }

        @Test("E40: ↵ pastes until the user chooses, and the choice is kept")
        func defaultActionStored() {
            #expect(settings.screenshotDefaultAction == .paste)
            settings.screenshotDefaultAction = .copy
            #expect(relaunchedDefaultAction() == .copy)
            preferences.defaults.set("future", forKey: "screenshotDefaultAction")
            #expect(relaunchedDefaultAction() == .paste)
        }

        private func relaunchedDefaultAction() -> ScreenshotDefaultAction {
            AppSettings(defaults: preferences.defaults, domain: preferences.name).screenshotDefaultAction
        }

        @Test("E41: a backup carries the default action, and one without it changes nothing")
        func defaultActionBackup() throws {
            settings.screenshotDefaultAction = .copy
            var exported = SettingsBackup()
            exported.settings = SettingsBackup.settingsData(from: settings)
            let imported = try JSONDecoder().decode(
                SettingsBackup.self, from: JSONEncoder().encode(exported))
            let otherPreferences = try ScratchDefaults("screenshots-import")
            let other = AppSettings(defaults: otherPreferences.defaults, domain: otherPreferences.name)
            _ = imported.applySettings(try #require(imported.settings), to: other)
            #expect(other.screenshotDefaultAction == .copy)

            _ = SettingsBackup().applySettings(SettingsBackup.SettingsData(), to: other)
            #expect(other.screenshotDefaultAction == .copy)
        }

        @Test("E41: the default action reaches the other Macs")
        func defaultActionSync() async throws {
            #expect(SettingsFileKey(rawValue: "screenshots.defaultAction") != nil)
            let macs = try await ThreeMacs.joined(syncsSettings: true)
            macs.at(10)
            macs.a.settings.screenshotDefaultAction = .copy
            try await macs.settle()
            for mac in [macs.b, macs.c] {
                #expect(mac.settings.screenshotDefaultAction == .copy)
            }
        }

        @Test("E18: turning the feature off deletes the text and keeps the folders")
        func turnedOffAndOn() async throws {
            let scenario = ScreenshotScenario(in: scratch)
            let coordinator = ScreenshotApp(
                scenario, settings: settings, in: scratch, preferences: preferences
            ).coordinator!
            settings.screenshotFolders = [a.url.path]
            coordinator.applySettings()
            await scenario.library.waitUntilSettled()
            #expect(scenario.library.results == nil)
            #expect(scenario.recognizer.calls == [])

            settings.screenshotsEnabled = true
            coordinator.applySettings()
            await scenario.library.waitUntilSettled()
            #expect(await scenario.search("invoice") == ["a3.png"])

            settings.screenshotsEnabled = false
            coordinator.applySettings()
            await scenario.library.waitUntilSettled()
            #expect(scenario.library.results == nil)
            #expect(!FileManager.default.fileExists(atPath: scenario.store.path))
            #expect(settings.screenshotFolders == [a.url.path])

            settings.screenshotsEnabled = true
            coordinator.applySettings()
            await scenario.library.waitUntilSettled()
            #expect(scenario.names == ["a3.png"])
        }

        @Test("E19: a folder removed in Settings leaves with its text")
        func removedFolder() async throws {
            let b = try ScreenshotFolder(scratch.url.appending(path: "B"))
            try b.add("b.png", text: "Keepsake", minute: 1)
            let scenario = ScreenshotScenario(in: scratch)
            let coordinator = ScreenshotApp(
                scenario, settings: settings, in: scratch, preferences: preferences
            ).coordinator!
            settings.screenshotsEnabled = true
            settings.screenshotFolders = [a.url.path, b.url.path]
            coordinator.applySettings()
            await scenario.library.waitUntilSettled()
            #expect(scenario.names.count == 4)

            settings.screenshotFolders = [b.url.path]
            coordinator.applySettings()
            await scenario.library.waitUntilSettled()
            #expect(scenario.names == ["b.png"])
            #expect(try !scenario.storeContains("invoice"))
        }

        @Test("R23: folders are kept from the home folder down, each once")
        func normalized() {
            let home = URL(filePath: "/Users/me", directoryHint: .isDirectory)
            let folders = ["~/Shots", "/Users/me/Shots", "/Users/me/Shots/", "/Volumes/X", "/Users/me", ""]
            #expect(
                ScreenshotFolderSetting.normalize(folders, homeDirectory: home)
                    == ["~/Shots", "/Volumes/X", "~"])
        }

        @Test(
            "A path that names no folder never turns into the disk or the home folder",
            arguments: [
                ("~", "/Users/me"), ("~/Shots", "/Users/me/Shots"), ("/Volumes/X", "/Volumes/X"),
                ("", nil), ("Shots", nil), ("~other/Shots", nil)
            ])
        func resolved(_ folder: String, _ path: String?) {
            let home = URL(filePath: "/Users/me", directoryHint: .isDirectory)
            #expect(ScreenshotFolderSetting.url(for: folder, homeDirectory: home)?.path == path)
        }

        @Test("E27: a folder that is missing or denied is marked", arguments: [0o000, 0o600, 0o700])
        func problems(mode: Int) throws {
            #expect(ScreenshotScanner.problem(with: scratch.url.appending(path: "Gone")) == .missing)
            try ScreenshotFolder.setPermissions(mode, of: a.url)
            defer { try? ScreenshotFolder.setPermissions(0o700, of: a.url) }
            #expect(ScreenshotScanner.problem(with: a.url) == (mode == 0o700 ? nil : .unreadable))
        }

        @Test("A chosen path that holds a file has no permission to check")
        func fileAsFolder() throws {
            #expect(ScreenshotScanner.problem(with: a.url.appending(path: "a3.png")) == .missing)
        }

        @Test("R21: Settings opens no folder while the feature is off")
        func problemsWhileOff() throws {
            let gone = scratch.url.appending(path: "Gone").path
            settings.screenshotFolders = [a.url.path, gone, "Shots"]
            #expect(ScreenshotsSettingsView.problems(in: settings, homeDirectory: scratch.url) == [:])
            settings.screenshotsEnabled = true
            #expect(
                ScreenshotsSettingsView.problems(in: settings, homeDirectory: scratch.url)
                    == [gone: .missing, "Shots": .missing])
        }

        /// Finder keeps a custom icon in a file inside the folder, so drawing it reads the folder.
        @Test("R21: a row reads its folder's icon only while the feature is on", arguments: [false, true])
        func rowIcon(isOn: Bool) {
            settings.screenshotFolders = [a.url.path]
            settings.screenshotsEnabled = isOn
            let host = NSHostingView(
                rootView: VStack { ScreenshotFoldersSection() }.environment(settings)
                    .environment(SettingsNavigationState(tab: .screenshots)))
            host.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
            host.layoutSubtreeIfNeeded()
            #expect((IconCache.cached(forFile: a.url.path) != nil) == isOn)
        }

        @Test("E20: a backup carries the folders and never turns the feature on")
        func backup() throws {
            settings.screenshotFolders = ["~/Pictures/Shots"]
            settings.screenshotsEnabled = true
            var exported = SettingsBackup()
            exported.settings = SettingsBackup.settingsData(from: settings)
            var json = try #require(
                try JSONSerialization.jsonObject(with: JSONEncoder().encode(exported)) as? [String: Any])
            var fields = try #require(json["settings"] as? [String: Any])
            #expect(fields["screenshotFolders"] as? [String] == ["~/Pictures/Shots"])
            #expect(fields["screenshotsEnabled"] == nil)

            fields["screenshotsEnabled"] = true
            json["settings"] = fields
            let imported = try JSONDecoder().decode(
                SettingsBackup.self, from: JSONSerialization.data(withJSONObject: json))
            let otherPreferences = try ScratchDefaults("screenshots-import")
            let other = AppSettings(defaults: otherPreferences.defaults, domain: otherPreferences.name)
            _ = imported.applySettings(try #require(imported.settings), to: other)
            #expect(other.screenshotFolders == ["~/Pictures/Shots"])
            #expect(!other.screenshotsEnabled)

            _ = SettingsBackup().applySettings(SettingsBackup.SettingsData(), to: other)
            #expect(other.screenshotFolders == ["~/Pictures/Shots"])
        }

        @Test("R21: the feature needs setting up until it is turned on")
        func setup() throws {
            let visibility = VisibilityStore(defaults: preferences.defaults)
            let feature = SetupFeature.pane(.screenshots)
            #expect(feature.needsSetup(settings: settings, visibility: visibility))
            settings.screenshotsEnabled = true
            #expect(!feature.needsSetup(settings: settings, visibility: visibility))
        }

        @Test("R22: a shortcut from another Mac says the feature needs setting up here")
        func commandSetup() {
            let bound = LauncherFileFormat.json([("search-screenshots", .init(alias: "shots"))])
            #expect(
                SettingsSyncSource.setupFeatures(for: .screenshotsCommands, value: bound)
                    == [.pane(.screenshots)])
        }

        @Test("R22, R23: the folders reach the other Macs and the switch does not")
        func folderSync() async throws {
            let macs = try await ThreeMacs.joined(syncsSettings: true)
            macs.at(10)
            macs.a.settings.screenshotFolders = ["~/Pictures/Shots"]
            macs.a.settings.screenshotsEnabled = true
            try await macs.settle()
            for mac in [macs.b, macs.c] {
                #expect(mac.settings.screenshotFolders == ["~/Pictures/Shots"])
                #expect(!mac.settings.screenshotsEnabled)
            }
        }
    }
}
