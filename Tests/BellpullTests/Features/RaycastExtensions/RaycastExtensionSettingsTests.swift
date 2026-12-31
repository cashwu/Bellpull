import Foundation
import Testing

@testable import Bellpull

/// R2, R3: consent to run extensions is given on this Mac, and nothing imported can give it.
@MainActor
struct RaycastExtensionSettingsTests {
    private nonisolated static let names = [
        "raycastExtensionsEnabled", "raycastExtensionsShowInLauncher",
        "raycastExtensionPackageManager", "raycastExtensionSearchPaths"
    ]

    @Test("R2: the feature is off until someone turns it on")
    func offByDefault() throws {
        let preferences = try ScratchDefaults("raycast-extension-settings")
        let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
        #expect(!settings.raycastExtensionsEnabled)
        #expect(settings.raycastExtensionsShowInLauncher)
        #expect(settings.raycastExtensionPackageManager == .automatic)
        #expect(settings.raycastExtensionSearchPaths.isEmpty)
    }

    @Test func choicesAreRemembered() throws {
        let preferences = try ScratchDefaults("raycast-extension-settings")
        func settings() -> AppSettings {
            AppSettings(defaults: preferences.defaults, domain: preferences.name)
        }
        let first = settings()
        first.raycastExtensionsEnabled = true
        first.raycastExtensionsShowInLauncher = false
        first.raycastExtensionPackageManager = .pnpm
        first.raycastExtensionSearchPaths = ["/opt/tools"]
        let second = settings()
        #expect(second.raycastExtensionsEnabled)
        #expect(!second.raycastExtensionsShowInLauncher)
        #expect(second.raycastExtensionPackageManager == .pnpm)
        #expect(second.raycastExtensionSearchPaths == ["/opt/tools"])
    }

    @Test("E6: no backup, settings.json or folder sync field stands for them", arguments: names)
    func stayOnThisMac(_ name: String) throws {
        let key = try #require(AppSettingsKey(rawValue: name))
        #expect(SettingsBackupCoverage.deliberatelyExcluded[name] != nil)
        #expect(!SettingsBackupCoverage.mirrored.values.contains(key))
        let backup = try JSONDecoder().decode(SettingsBackup.SettingsData.self, from: Data("{}".utf8))
        #expect(!Mirror(reflecting: backup).children.contains { $0.label == name })
        // Folder sync carries exactly what settings.json does.
        #expect(!SettingsFileKey.allCases.contains { $0.rawValue.lowercased().contains("raycast") })
    }

    @Test("E5: a backup that claims consent is read without it")
    func backupCannotTurnItOn() throws {
        let data = Data(#"{"raycastExtensionsEnabled": true, "clipboardEnabled": true}"#.utf8)
        let read = try JSONDecoder().decode(SettingsBackup.SettingsData.self, from: data)
        let again = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(read)) as? [String: Any])
        #expect(again["clipboardEnabled"] as? Bool == true)
        #expect(again["raycastExtensionsEnabled"] == nil)
    }
}
