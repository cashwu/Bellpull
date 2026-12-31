import AppKit
import Carbon.HIToolbox
import Foundation
import Testing

@testable import Bellpull

/// The manager over a scratch library: its own folders, preferences and launcher index.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RaycastExtensionManagerTests {
    private let scratch: ScratchDirectory
    private let preferences: ScratchDefaults
    private let locations: RaycastExtensionLocations
    private let index: AppIndex
    private let manager: RaycastExtensionManager

    init() throws {
        scratch = try ScratchDirectory("raycast-manager")
        preferences = try ScratchDefaults("raycast-manager")
        locations = RaycastExtensionLocations(root: scratch.url.appending(path: "Library"))
        index = AppIndex(
            ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
            aliases: AliasStore(defaults: preferences.defaults))
        manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .none, locations: locations,
            temporaryDirectory: scratch.url, defaults: preferences.defaults)
        manager.start(appIndex: index, coordinator: nil)
    }

    private func command(
        _ name: String, mode: String = "no-view", more: [String: Any] = [:]
    ) -> [String: Any] {
        ["name": name, "title": name.capitalized, "mode": mode].merging(more) { $1 }
    }

    /// An extension already in the library, as an install leaves it.
    private func place(
        _ name: String, commands: [[String: Any]], code: String = "module.exports.default = async () => {};"
    ) throws {
        let folder = locations.extensions.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["name": name, "title": name, "commands": commands])
            .write(to: folder.appending(path: "package.json"))
        for command in commands {
            let file = folder.appending(path: "\(command["name"] ?? "").js")
            try Data(code.utf8).write(to: file)
        }
    }

    private var rows: [String] { index.apps.filter { $0.kind == .raycastCommand }.map(\.id) }

    private func run(_ name: String, _ command: String) async throws {
        let owner = try #require(manager.extensionNamed(name))
        await manager.run(owner, command: try #require(owner.command(named: command)))
    }

    private func wait(until condition: () -> Bool) async throws {
        while !condition() { try await Task.sleep(for: .milliseconds(10)) }
    }

    // MARK: - The switch

    @Test("E1: nothing is read or listed until the feature is on")
    func offReadsNothing() async throws {
        try place("hello", commands: [command("greet")])
        await manager.refresh()
        #expect(manager.installed.isEmpty)
        #expect(rows.isEmpty)
        #expect(manager.menuBars == nil)
        #expect(!FileManager.default.fileExists(atPath: locations.storage.path))
    }

    @Test("E3: every command is a row under its own ID")
    func commandsAreRows() async throws {
        try place("hello", commands: [command("greet"), command("wave")])
        await manager.setEnabled(true)
        #expect(Set(rows) == ["raycast-extension:hello/greet", "raycast-extension:hello/wave"])
    }

    @Test("off the launcher, the commands stay installed")
    func hiddenFromTheLauncher() async throws {
        try place("hello", commands: [command("greet")])
        await manager.setEnabled(true)
        manager.setShowsInLauncher(false)
        #expect(rows.isEmpty)
        #expect(manager.launcherEntry(forEntryID: "raycast-extension:hello/greet") != nil)
        manager.setShowsInLauncher(true)
        #expect(rows == ["raycast-extension:hello/greet"])
    }

    @Test("E4: turning it off stops the running command and keeps its files and data")
    func turningOffMidRun() async throws {
        try place(
            "hello", commands: [command("greet")],
            code: "module.exports.default = () => new Promise(() => {});")
        await manager.setEnabled(true)
        manager.storage.setPreference(extension: "hello", key: "token", value: .string("kept"))
        try await run("hello", "greet")
        #expect(manager.running != nil)

        await manager.setEnabled(false)
        #expect(manager.running == nil)
        #expect(manager.state == .idle)
        #expect(rows.isEmpty)

        await manager.setEnabled(true)
        #expect(rows == ["raycast-extension:hello/greet"])
        #expect(manager.storage.preference(extension: "hello", key: "token") == .string("kept"))
    }

    /// It waits before it writes, so what ran before the switch moved is not mistaken for a leak.
    @Test("a command still starting when it is turned off never gets to run")
    func turningOffWhileStarting() async throws {
        try place(
            "hello", commands: [command("greet")],
            code: """
                const { LocalStorage } = require("@raycast/api");
                module.exports.default = async () => {
                  await new Promise(resolve => setTimeout(resolve, 300));
                  await LocalStorage.setItem("ran", "yes");
                };
                """)
        await manager.setEnabled(true)
        let starting = Task { try await run("hello", "greet") }
        try await wait { manager.running != nil }
        await manager.setEnabled(false)
        try await starting.value
        try await Task.sleep(for: .milliseconds(600))
        #expect(manager.running == nil)
        #expect(manager.storage.localStorageValue(extension: "hello", key: "ran") == nil)
    }

    @Test("Settings cannot install while it is off")
    func settingsCallsWhileOff() async throws {
        let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
        await #expect(throws: (any Error).self) {
            try await manager.perform(.installFolder(scratch.url), settings: settings) { _ in }
        }
        #expect(!FileManager.default.fileExists(atPath: locations.extensions.path))
    }

    // MARK: - Running

    @Test("E12: a command that throws reports it, and the next one still runs")
    func failureIsContained() async throws {
        try place(
            "broken", commands: [command("greet")],
            code: "module.exports.default = async () => { throw new Error('out of milk'); };")
        try place(
            "hello", commands: [command("greet")],
            code: """
                const { LocalStorage } = require("@raycast/api");
                module.exports.default = async () => { await LocalStorage.setItem("ran", "yes"); };
                """)
        await manager.setEnabled(true)
        try await run("broken", "greet")
        try await wait { if case .failed = manager.state { true } else { false } }
        guard case .failed(let message) = manager.state else { return }
        #expect(message.contains("out of milk"))

        try await run("hello", "greet")
        try await wait { manager.running == nil }
        #expect(manager.storage.localStorageValue(extension: "hello", key: "ran") == .string("yes"))
    }

    @Test("a command run while the last one is still stopping gets a context of its own")
    func runDuringStop() async throws {
        try place(
            "busy", commands: [command("greet")],
            code: """
                module.exports.default = () => new Promise(() => {
                  setInterval(() => { const end = Date.now() + 60; while (Date.now() < end) {} }, 1);
                });
                """)
        try place(
            "hello", commands: [command("greet")],
            code: """
                const { LocalStorage } = require("@raycast/api");
                module.exports.default = async () => { await LocalStorage.setItem("ran", "yes"); };
                """)
        await manager.setEnabled(true)
        try await run("busy", "greet")
        try await Task.sleep(for: .milliseconds(100))
        let stopping = Task { await manager.stop() }
        await Task.yield()
        try await run("hello", "greet")
        await stopping.value
        let deadline = ContinuousClock.now + .seconds(5)
        while manager.running != nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(manager.storage.localStorageValue(extension: "hello", key: "ran") == .string("yes"))
    }

    /// Holds the JavaScript queue, then writes: what a slow action does as someone leaves it.
    private static let writesLate = """
        const { LocalStorage } = require("@raycast/api");
        module.exports.default = () => new Promise(() => {
          setTimeout(() => {
            const end = Date.now() + 400;
            while (Date.now() < end) {}
            LocalStorage.setItem("late", "yes");
          }, 1);
        });
        """
    private static let writesAtOnce = """
        const { LocalStorage } = require("@raycast/api");
        module.exports.default = async () => { await LocalStorage.setItem("ran", "yes"); };
        """

    @Test("what a command writes as it is stopped stays its own")
    func lateWrite() async throws {
        try place("slow", commands: [command("greet")], code: Self.writesLate)
        try place("hello", commands: [command("greet")], code: Self.writesAtOnce)
        await manager.setEnabled(true)
        try await run("slow", "greet")
        try await Task.sleep(for: .milliseconds(100))
        let stopping = Task { await manager.stop() }
        await Task.yield()
        try await run("hello", "greet")
        await stopping.value
        try await wait { manager.storage.localStorageValue(extension: "hello", key: "ran") != nil }
        #expect(manager.storage.localStorageValue(extension: "slow", key: "late") == .string("yes"))
        #expect(manager.storage.localStorageValue(extension: "hello", key: "late") == nil)
    }

    @Test("a timer still turning as its command is stopped writes nothing for the next one")
    func lateTimer() async throws {
        try place(
            "slow", commands: [command("greet")],
            code: """
                const { LocalStorage } = require("@raycast/api");
                module.exports.default = () => new Promise(() => {
                  setInterval(() => {
                    const end = Date.now() + 150;
                    while (Date.now() < end) {}
                    LocalStorage.setItem("late", "yes");
                  }, 1);
                });
                """)
        try place(
            "hello", commands: [command("greet")],
            code: "module.exports.default = () => new Promise(() => {});")
        await manager.setEnabled(true)
        for _ in 1...3 {
            try await run("slow", "greet")
            try await Task.sleep(for: .milliseconds(100))
            try await run("hello", "greet")
            try await Task.sleep(for: .milliseconds(300))
            #expect(manager.storage.localStorageValue(extension: "hello", key: "late") == nil)
        }
    }

    @Test("a command that launches another and then leaves doesn't cancel it")
    func launchThenLeave() async throws {
        try place("slow", commands: [command("greet")], code: Self.writesLate)
        try place("hello", commands: [command("greet")], code: Self.writesAtOnce)
        await manager.setEnabled(true)
        try await run("slow", "greet")
        try await Task.sleep(for: .milliseconds(100))
        let launched = Task { try await run("hello", "greet") }
        await Task.yield()
        await manager.stopCurrent()
        try await launched.value
        try await Task.sleep(for: .milliseconds(300))
        #expect(manager.storage.localStorageValue(extension: "hello", key: "ran") == .string("yes"))
    }

    @Test("of two commands run while one is stopping, the later wins")
    func overlappingRuns() async throws {
        try place("slow", commands: [command("greet")], code: Self.writesLate)
        for name in ["first", "second"] {
            try place(name, commands: [command("greet")], code: Self.writesAtOnce)
        }
        await manager.setEnabled(true)
        try await run("slow", "greet")
        try await Task.sleep(for: .milliseconds(100))
        let first = Task { try await run("first", "greet") }
        await Task.yield()
        try await run("second", "greet")
        try await first.value
        try await wait { manager.storage.localStorageValue(extension: "second", key: "ran") != nil }
        #expect(manager.storage.localStorageValue(extension: "first", key: "ran") == nil)
    }

    @Test("a background run that ends at once is recorded at once")
    func instantBackgroundRun() async throws {
        try place("hello", commands: [command("tick", more: ["interval": "10m"])])
        await manager.setEnabled(true)
        manager.refreshNow(try #require(manager.launcherEntry(forEntryID: "raycast-extension:hello/tick")))
        let deadline = ContinuousClock.now + .seconds(5)
        while manager.backgroundInfo(extension: "hello", command: "tick").lastRun == nil,
            ContinuousClock.now < deadline
        {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(manager.backgroundInfo(extension: "hello", command: "tick").lastRun != nil)
        #expect(manager.backgroundInfo(extension: "hello", command: "tick").lastError == nil)
    }

    @Test("a reinstall with new artwork redraws the row")
    func reinstalledArtwork() async throws {
        let source = scratch.url.appending(path: "source", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: source.appending(path: "assets"), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: [
            "name": "hello", "title": "Hello", "icon": "icon.png", "commands": [command("greet")]
        ]).write(to: source.appending(path: "package.json"))
        try Data(Self.writesAtOnce.utf8).write(to: source.appending(path: "greet.js"))
        await manager.setEnabled(true)
        var icons: [EntryIcon?] = []
        for artwork in ["one", "two"] {
            try Data(artwork.utf8).write(to: source.appending(path: "assets/icon.png"))
            try await manager.install(from: source)
            icons.append(manager.launcherEntry(forEntryID: "raycast-extension:hello/greet")?.iconOverride)
        }
        #expect(icons[0] != nil)
        #expect(icons[0] != icons[1])
    }

    @Test("E15: a missing required preference stops the command before it runs")
    func requiredPreference() async throws {
        let required: [String: Any] = [
            "name": "token", "title": "API Token", "type": "textfield", "required": true
        ]
        try place("hello", commands: [command("greet", more: ["preferences": [required]])])
        await manager.setEnabled(true)
        try await run("hello", "greet")
        guard case .needsPreferences(let message) = manager.state else {
            Issue.record("\(manager.state)")
            return
        }
        #expect(message.contains("API Token"))
    }

    @Test("E20: a background run changes the subtitle and nothing else")
    func backgroundRefresh() async throws {
        try place(
            "hello", commands: [command("tick", more: ["interval": "10m"])],
            code: """
                const { updateCommandMetadata, showToast, showHUD } = require("@raycast/api");
                module.exports.default = async () => {
                  await showToast({ title: "Toast" });
                  await showHUD("HUD");
                  await updateCommandMetadata({ subtitle: "Three left" });
                };
                """)
        await manager.setEnabled(true)
        let entry = try #require(manager.launcherEntry(forEntryID: "raycast-extension:hello/tick"))
        manager.refreshNow(entry)
        try await wait { manager.backgroundInfo(extension: "hello", command: "tick").lastRun != nil }
        #expect(index.apps.first { $0.kind == .raycastCommand }?.subtitle == "Three left")
        #expect(manager.toasts.isEmpty)
        #expect(manager.running == nil)
        #expect(manager.backgroundInfo(extension: "hello", command: "tick").lastError == nil)
    }

    // MARK: - Removing

    @Test("E8: an uninstall clears everything of its own and nothing of the others")
    func uninstall() async throws {
        for name in ["hello", "other"] {
            try place(name, commands: [command("greet")])
        }
        await manager.setEnabled(true)
        let icon = RaycastExtensionAppearance(symbol: "star")
        for name in ["hello", "other"] {
            manager.storage.setPreference(extension: name, key: "token", value: .string(name))
            manager.updateCommandMetadata(
                subtitle: "Sub", for: RaycastExtensionCommandRef(extensionName: name, commandName: "greet"))
            manager.setAppearance(icon, for: name)
            try FileManager.default.createDirectory(
                at: locations.support(for: name), withIntermediateDirectories: true)
        }
        var cleared: [String] = []
        manager.onDidUninstall = { cleared += $0 }

        await manager.uninstall(try #require(manager.extensionNamed("hello")))
        manager.storage.flush()
        #expect(cleared == ["raycast-extension:hello/greet"])
        #expect(rows == ["raycast-extension:other/greet"])
        #expect(manager.storage.preference(extension: "hello", key: "token") == nil)
        #expect(manager.backgroundInfo(extension: "hello", command: "greet").subtitle == nil)
        #expect(manager.appearances.appearance(for: "hello") == nil)
        for directory in [locations.extensions, locations.support, locations.storage] {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            #expect(!names.contains { $0.hasPrefix("hello") }, "\(directory.lastPathComponent)")
            #expect(names.contains { $0.hasPrefix("other") }, "\(directory.lastPathComponent)")
        }
        #expect(manager.storage.preference(extension: "other", key: "token") == .string("other"))
        #expect(manager.backgroundInfo(extension: "other", command: "greet").subtitle == "Sub")
        #expect(manager.appearances.appearance(for: "other") == icon)
    }

    @Test("an uninstall during its background run leaves no record of it")
    func uninstallDuringBackgroundRun() async throws {
        try place(
            "hello", commands: [command("tick", more: ["interval": "10m"])],
            code: "module.exports.default = () => new Promise(() => {});")
        await manager.setEnabled(true)
        let entry = try #require(manager.launcherEntry(forEntryID: "raycast-extension:hello/tick"))
        manager.refreshNow(entry)
        try await wait { manager.activeLaunchType == .background }
        try await Task.sleep(for: .milliseconds(200))
        await manager.uninstall(try #require(manager.extensionNamed("hello")))
        try await Task.sleep(for: .milliseconds(200))
        #expect(
            manager.backgroundInfo(extension: "hello", command: "tick") == RaycastExtensionCommandMetadata())
    }

    // MARK: - Shortcuts

    @Test("E7: removing one extension leaves a same-named command's shortcut in the other")
    func shortcutsStayApart() throws {
        let hello = "raycast-extension:hello/greet"
        let other = "raycast-extension:other/greet"
        let center = FakeHotKeyCenter()
        let hotKeys = shortcuts(center)
        var ran: [String] = []
        hotKeys.onRunRaycastCommand = { ran.append($0) }
        bind([hello: kVK_ANSI_G, other: kVK_ANSI_H], in: hotKeys)
        for entryID in [hello, other] {
            try #require(center.entries[HotKeyAction.raycastCommand(entryID: entryID).defaultsKey]).tap()
        }
        #expect(ran == [hello, other])

        RaycastExtensionCoordinator.removeReferences(
            to: [hello], hotKeys: hotKeys,
            ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
            favorites: FavoritesStore(defaults: preferences.defaults),
            visibility: VisibilityStore(defaults: preferences.defaults),
            aliases: AliasStore(defaults: preferences.defaults))
        #expect(Set(center.entries.keys) == [HotKeyAction.raycastCommand(entryID: other).defaultsKey])
        #expect(hotKeys.boundRaycastCommandEntryIDs == [other])
    }

    @Test("E19: a relaunch with the feature off keeps the shortcut and the alias for when it is back on")
    func shortcutsOutliveAnOffRelaunch() throws {
        let entryID = "raycast-extension:hello/greet"
        let key = HotKeyAction.raycastCommand(entryID: entryID).defaultsKey
        bind([entryID: kVK_ANSI_G], in: shortcuts(FakeHotKeyCenter()))
        AliasStore(defaults: preferences.defaults).setAlias("hi", for: entryID)

        let center = FakeHotKeyCenter()
        let hotKeys = shortcuts(center)
        var isOn = false
        hotKeys.allowsAction = { _ in isOn }
        hotKeys.load(
            customCommandIDs: [], quicklinkIDs: [], windowLayoutIDs: [], windowRoomIDs: [],
            customWindowSizeIDs: [], quickActionIDs: [])
        hotKeys.activate()
        #expect(center.entries[key] == nil)

        isOn = true
        hotKeys.applyAllowance()
        #expect(center.entries[key] != nil)
        #expect(AliasStore(defaults: preferences.defaults).alias(for: entryID) == "hi")
    }

    private func shortcuts(_ center: FakeHotKeyCenter) -> HotKeyManager {
        HotKeyManager(defaults: preferences.defaults, center: center)
    }

    private func bind(_ keys: [String: Int], in hotKeys: HotKeyManager) {
        hotKeys.activate()
        for (entryID, key) in keys {
            hotKeys.setBinding(
                .combo(KeyShortcut(carbonKeyCode: key, carbonModifiers: cmdKey | optionKey)),
                for: .raycastCommand(entryID: entryID))
        }
    }
}
