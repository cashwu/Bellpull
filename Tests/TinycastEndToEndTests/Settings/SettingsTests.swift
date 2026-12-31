import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Settings")
    struct SettingsTests {
        @Test(arguments: Launch.palettes)
        func closingTheMainAppAlsoEndsItsSettingsProcess(_ layout: Launch) async throws {
            try await EndToEnd.run(layout) { desktop in
                let main = try #require(instances.first)
                desktop.command(",")
                try desktop.search().requireGone()
                try await waitFor { instances.contains { $0 != main && $0.isActive } }
                let child = try #require(instances.first { $0 != main })
                #expect(instances.count == 2)
                #expect(child.activationPolicy == .regular)
                desktop.app.terminate()
                try await waitFor { child.isTerminated }
                try desktop.relaunch()
                #expect(instances.count == 1)
            }
        }

        @Test(arguments: Launch.palettes)
        func turningOffEmojiClosesThePickerAndSurvivesRelaunch(_ layout: Launch) async throws {
            try await EndToEnd.run(
                layout, saved: { ["folderSyncFolder": SyncedMac.folder(in: $0).path] },
                prepare: SyncedMac.makeFolder
            ) { desktop in
                let other = SyncedMac(home: desktop.home)
                let name = "Search Emoji & Symbols"
                try desktop.launch(name)
                try desktop.search("emoji").requireText("")
                try await other.waitUntilJoined()
                try other.set("emoji.enabled", to: false)
                try desktop.search("emoji").requireGone()
                try desktop.search().requireText("")
                desktop.app.typeText(name)
                try desktop.app.staticTexts["Run Shell Command"].firstMatch.requireVisible()
                try desktop.app.staticTexts[name].requireGone()

                // Without the folder, the saved switch is the only source of the value at launch.
                desktop.app.terminate()
                try await waitFor { instances.isEmpty }
                #expect(EndToEnd.savedPreference("emojiEnabled") as? Bool == false)
                let folder = SyncedMac.folder(in: desktop.home)
                let away = desktop.home.appending(path: "Away", directoryHint: .isDirectory)
                try FileManager.default.moveItem(at: folder, to: away)
                try desktop.relaunch()
                desktop.app.typeText(name)
                try desktop.app.staticTexts["Run Shell Command"].firstMatch.requireVisible()
                try desktop.app.staticTexts[name].requireGone()

                try FileManager.default.moveItem(at: away, to: folder)
                try other.set("emoji.enabled", to: true)
                try desktop.app.staticTexts[name].requireVisible()
                desktop.key(.return)
                try desktop.search("emoji").requireText("")
            }
        }

        private var instances: [NSRunningApplication] {
            NSRunningApplication.runningApplications(withBundleIdentifier: EndToEnd.bundleID)
        }

        private func waitFor(
            _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
        ) async throws {
            let deadline = ContinuousClock.now + .seconds(4)
            while !condition() && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
            }
            try #require(condition(), sourceLocation: sourceLocation)
        }
    }
}
