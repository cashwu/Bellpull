import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    /// The pane this fork gives chat presets. The example numbers are the design's.
    @MainActor
    @Suite("Chat Presets Pane")
    struct ChatPresetsPaneTests {
        private static let preset = "html comic"
        private static let added = "Reviewer"
        private static let aliases = ["chat-preset:6f1b0c52-6a0b-4b7e-9c55-0d5b8f0e7a11": "comic"]
        /// Known only from the stub command's list; without it the row shows the bare ID.
        private static let modelName = "Sketch One"
        /// In the repository, as macOS won't run a file the sandboxed test runner wrote.
        private static let command = URL(filePath: #filePath)
            .appending(path: "../../Fixtures/cursor-agent-stub.sh").standardizedFileURL.path

        @Test("E21: presets are managed on their own pane, not in AI's")
        func presetsAreManagedOnTheirOwnPane() async throws {
            try await run(aiEnabled: true) { desktop in
                let main = try #require(instances.first)
                let settings = desktop.app
                try await open("settings/chat-presets")
                try await drive(settings, notBeing: main, showing: "Chat Presets")
                try settings.staticTexts[Self.preset].requireVisible()
                try settings.staticTexts[Self.modelName].requireVisible()
                try settings.staticTexts["Tinycast AI is off"].requireGone()

                try settings.buttons["Add Chat Preset"].clickWhenReady()
                let name = settings.textFields["Writing Assistant"]
                try name.clickWhenReady()
                settings.typeText(Self.added)
                // A text editor reports itself disabled, so it can't be waited on as ready.
                let instructions = settings.textViews.firstMatch
                try instructions.requireVisible()
                instructions.click()
                settings.typeText("Review the text.")
                try settings.buttons["Save"].clickWhenReady()
                try settings.staticTexts[Self.added].requireVisible()
                #expect(savedNames(in: desktop) == [Self.preset, Self.added])

                try settings.buttons["Edit \(Self.added)"].clickWhenReady()
                try name.clickWhenReady()
                settings.typeKey("a", modifierFlags: .command)
                settings.typeText("Editor")
                try settings.buttons["Save"].clickWhenReady()
                try settings.staticTexts["Editor"].requireVisible()
                try settings.staticTexts[Self.added].requireGone()

                try settings.buttons["Delete Editor"].clickWhenReady()
                try settings.buttons["Delete"].firstMatch.clickWhenReady()
                try settings.staticTexts["Editor"].requireGone()
                #expect(savedNames(in: desktop) == [Self.preset])

                try await open("settings/ai")
                try await drive(settings, notBeing: main, showing: "AI")
                // The section after the one that moved, so rows out of view count as present too.
                try settings.staticTexts["No MCP servers yet."].requireVisible()
                try settings.buttons["Add Chat Preset"].requireGone()
                try settings.staticTexts[Self.preset].requireGone()

                try await open("command/ai-chat-window")
                try await drive(desktop.app, being: main, showing: "New Chat")
                let picker = desktop.app.windows["New Chat"].descendants(matching: .any).matching(
                    NSPredicate(format: "title == 'Preset' OR label == 'Preset' OR value == 'Preset'")
                ).firstMatch
                try picker.requireVisible()
                picker.click()
                try desktop.app.menuItems["Manage Presets…"].clickWhenReady()
                try await drive(settings, notBeing: main, showing: "Chat Presets")
                try settings.staticTexts[Self.preset].requireVisible()
            }
        }

        @Test("E22: with AI off the pane says so and leads to its switch")
        func aPaneWithAIOffLeadsToItsSwitch() async throws {
            try await run(aiEnabled: false) { desktop in
                let main = try #require(instances.first)
                let settings = desktop.app
                try await open("settings/chat-presets")
                try await drive(settings, notBeing: main, showing: "Chat Presets")
                let notice = settings.staticTexts["Tinycast AI is off"]
                let add = settings.buttons["Add Chat Preset"]
                try notice.requireVisible()
                try add.requireVisible()
                #expect(!add.isEnabled)

                try settings.buttons["AI Settings…"].clickWhenReady()
                try settings.windows["AI"].requireVisible()
                try settings.switches.firstMatch.clickWhenReady()
                try await waitFor { EndToEnd.savedPreference("aiEnabled") as? Bool == true }

                try settings.buttons["Back"].clickWhenReady()
                try settings.windows["Chat Presets"].requireVisible()
                try settings.staticTexts[Self.preset].requireVisible()
                try notice.requireGone()
                #expect(add.isEnabled)
            }
        }

        /// The switch can move while the pane is open, here through folder sync.
        @Test("E22: turning AI on elsewhere fills in the open pane")
        func turningAIOnElsewhereFillsInTheOpenPane() async throws {
            try await run(aiEnabled: false, syncs: true) { desktop in
                let main = try #require(instances.first)
                let settings = desktop.app
                try await open("settings/chat-presets")
                try await drive(settings, notBeing: main, showing: "Chat Presets")
                let notice = settings.staticTexts["Tinycast AI is off"]
                try notice.requireVisible()

                let other = SyncedMac(home: desktop.home)
                try await other.waitUntilJoined()
                try other.set("ai.enabled", to: true)
                try notice.requireGone()
                try settings.staticTexts[Self.preset].requireVisible()
                try settings.staticTexts[Self.modelName].requireVisible()
            }
        }

        /// Settings asks the main app to delete, which clears the alias and the launcher's row with it.
        @Test("E3, E5: the launcher follows a preset added or deleted in Settings, alias included")
        func theLauncherFollowsThePane() async throws {
            try await run(aiEnabled: true) { desktop in
                let main = try #require(instances.first)
                let settings = desktop.app
                try await open("settings/chat-presets")
                try await drive(settings, notBeing: main, showing: "Chat Presets")
                #expect(EndToEnd.savedPreference("launcherAliases") as? [String: String] == Self.aliases)
                try settings.buttons["Delete \(Self.preset)"].clickWhenReady()
                try settings.buttons["Delete"].firstMatch.clickWhenReady()
                try settings.staticTexts[Self.preset].requireGone()
                #expect(savedNames(in: desktop).isEmpty)
                try await waitFor {
                    (EndToEnd.savedPreference("launcherAliases") as? [String: String] ?? [:]).isEmpty
                }

                try settings.buttons["Add Chat Preset"].clickWhenReady()
                try settings.textFields["Writing Assistant"].clickWhenReady()
                settings.typeText(Self.added)
                let instructions = settings.textViews.firstMatch
                try instructions.requireVisible()
                instructions.click()
                settings.typeText("Review the text.")
                try settings.buttons["Save"].clickWhenReady()
                try settings.staticTexts[Self.added].requireVisible()

                try await open("search")
                try await drive(desktop.app, being: main, showing: desktop.search())
                try desktop.search().requireText("")
                desktop.app.typeText("chat presets")
                try desktop.app.staticTexts[Self.added].requireVisible()
                try desktop.app.staticTexts[Self.preset].requireGone()
            }
        }

        @Test("E10, E19: where a preset opens and its alias are set on the pane and work at once")
        func aPresetsPlaceAndAliasAreSetOnThePane() async throws {
            try await run(aiEnabled: true) { desktop in
                let main = try #require(instances.first)
                let settings = desktop.app
                try await open("settings/chat-presets")
                try await drive(settings, notBeing: main, showing: "Chat Presets")
                try settings.buttons["Edit \(Self.preset)"].clickWhenReady()
                try settings.popUpButtons.matching(
                    NSPredicate(format: "value == 'AI Chat Window'")
                ).firstMatch.clickWhenReady()
                try settings.menuItems["Quick AI"].clickWhenReady()
                try settings.buttons["Save"].clickWhenReady()
                try settings.buttons["Save"].requireGone()

                let alias = settings.textFields.matching(NSPredicate(format: "value == 'comic'")).firstMatch
                try alias.requireVisible()
                alias.click()
                settings.typeKey("a", modifierFlags: .command)
                settings.typeText("zq\n")
                try await waitFor {
                    (EndToEnd.savedPreference("launcherAliases") as? [String: String])?.values.first == "zq"
                }

                try await open("search")
                try await drive(desktop.app, being: main, showing: desktop.search())
                try desktop.search().requireText("")
                desktop.app.typeText("zq")
                try desktop.app.staticTexts[Self.preset].requireVisible()
                desktop.key(.return)
                try desktop.search("ai").requireText("")
            }
        }

        // MARK: Setup

        private func run(
            aiEnabled: Bool, syncs: Bool = false, _ steps: @MainActor (Desktop) async throws -> Void
        ) async throws {
            try await EndToEnd.run(
                .expanded,
                saved: { home in
                    var saved = preferences(aiEnabled: aiEnabled)
                    if syncs { saved["folderSyncFolder"] = SyncedMac.folder(in: home).path }
                    return saved
                },
                prepare: { support in
                    if syncs { try SyncedMac.makeFolder(support) }
                    try savePreset(support)
                }
            ) { desktop in
                let main = try #require(instances.first)
                var failure: (any Error)?
                do { try await steps(desktop) } catch { failure = error }
                // Settings outlives the main app for a moment, which would block the next launch.
                follow(main, in: desktop.app)
                desktop.app.terminate()
                try await waitFor { instances.isEmpty }
                if let failure { throw failure }
            }
        }

        /// Settings' process misses the launch arguments, so its language is saved instead. The only
        /// provider is the stub command, so nothing is contacted.
        private func preferences(aiEnabled: Bool) -> [String: Any] {
            let overrides = #"{"cursor":{"commandPath":"\#(Self.command)","environmentNames":[]}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": aiEnabled,
                "aiDisabledRoutes": ["appleIntelligence"],
                "aiInstalledProviders": Data(#"["cursor"]"#.utf8),
                "aiInstalledOverrides": Data(overrides.utf8), "launcherAliases": Self.aliases
            ]
        }

        private func savePreset(_ support: URL) throws {
            let preset = """
                [{"id":"6F1B0C52-6A0B-4B7E-9C55-0D5B8F0E7A11","name":"\(Self.preset)",\
                "instructions":"Draw it as a comic.","toolScope":{"isEnabled":true,"excluded":[]},\
                "model":{"cursor":{"model":"sketch-1"}},"createdAt":0}]
                """
            try Data(preset.utf8).write(to: support.appending(path: "chat-presets.json"))
        }

        private func savedNames(in desktop: Desktop) -> [String] {
            struct Preset: Decodable { let name: String }
            let file = desktop.support.appending(path: "chat-presets.json")
            let presets = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Preset].self, from: $0) }
            return presets?.map(\.name) ?? []
        }

        // MARK: Settings' own process

        private func drive(
            _ app: XCUIApplication, notBeing main: NSRunningApplication, showing window: String
        ) async throws {
            try await waitFor { instances.contains { $0 != main } }
            let settings = try #require(instances.first { $0 != main })
            try await drive(app, being: settings, showing: window)
        }

        /// Both processes share a bundle ID, and XCUITest has no public way to pick one of them: it
        /// follows one PID and state for the bundle, and goes back to the main app's by itself when
        /// focus moves. So this insists until the choice has held for a moment.
        private func drive(
            _ app: XCUIApplication, being instance: NSRunningApplication, showing window: String
        ) async throws {
            try await drive(app, being: instance, showing: app.windows[window])
        }

        private func drive(
            _ app: XCUIApplication, being instance: NSRunningApplication, showing element: XCUIElement
        ) async throws {
            var held = 0
            let deadline = ContinuousClock.now + .seconds(10)
            while held < 3, ContinuousClock.now < deadline {
                if app.value(forKey: "processID") as? Int32 != instance.processIdentifier {
                    held = 0
                }
                follow(instance, in: app)
                held = element.exists ? held + 1 : 0
                try await Task.sleep(for: .milliseconds(200))
            }
            try #require(held == 3, "No \(element)")
        }

        private func follow(_ instance: NSRunningApplication, in app: XCUIApplication) {
            app.setValue(instance.processIdentifier, forKey: "processID")
            app.setValue(XCUIApplication.State.runningForeground.rawValue, forKey: "state")
        }

        /// `Desktop.reopen` expects one process, and Settings' own is a second.
        private func open(_ route: String) async throws {
            let url = try #require(URL(string: "tinycast-dev-e2e://\(route)"))
            let bundle = try #require(instances.first?.bundleURL)
            _ = try await NSWorkspace.shared.open(
                [url], withApplicationAt: bundle, configuration: NSWorkspace.OpenConfiguration())
        }

        private var instances: [NSRunningApplication] {
            NSRunningApplication.runningApplications(withBundleIdentifier: EndToEnd.bundleID)
        }

        private func waitFor(
            _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
        ) async throws {
            let deadline = ContinuousClock.now + .seconds(5)
            while !condition() && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
            }
            try #require(condition(), sourceLocation: sourceLocation)
        }
    }
}
