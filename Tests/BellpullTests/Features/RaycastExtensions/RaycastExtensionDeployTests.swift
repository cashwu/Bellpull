import Carbon.HIToolbox
import Foundation
import Testing

@testable import Bellpull

/// The extensions an app ships, against a scratch app folder and a scratch library.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RaycastExtensionDeployTests {
    private let scratch: ScratchDirectory
    private let preferences: ScratchDefaults
    private let locations: RaycastExtensionLocations
    private let index: AppIndex
    private let ranking: LauncherRankingStore
    private let aliases: AliasStore
    private let visibility: VisibilityStore
    private let favorites: FavoritesStore
    private let hotKeys: HotKeyManager
    private let fm = FileManager.default

    /// Stands in for `Resources/RaycastExtensions` in the app.
    private var app: URL { scratch.url.appending(path: "App", directoryHint: .isDirectory) }
    private var hello: URL { locations.extensions.appending(path: "hello", directoryHint: .isDirectory) }

    init() throws {
        scratch = try ScratchDirectory("raycast-deploy")
        preferences = try ScratchDefaults("raycast-deploy")
        locations = RaycastExtensionLocations(root: scratch.url.appending(path: "Library"))
        ranking = LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json"))
        index = AppIndex(
            ranking: ranking,
            aliases: AliasStore(defaults: preferences.defaults))
        aliases = AliasStore(defaults: preferences.defaults)
        visibility = VisibilityStore(defaults: preferences.defaults)
        favorites = FavoritesStore(defaults: preferences.defaults)
        hotKeys = HotKeyManager(defaults: preferences.defaults, center: FakeHotKeyCenter())
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        try Data("* -whitespace\n".utf8).write(to: app.appending(path: ".gitattributes"))
    }

    // MARK: - Fixtures

    private static let builtIn = """
        const { LocalStorage } = require("@raycast/api");
        module.exports.default = async () => { await LocalStorage.setItem("ran", "built-in"); };
        """
    private static let users = """
        const { LocalStorage } = require("@raycast/api");
        module.exports.default = async () => { await LocalStorage.setItem("ran", "user's"); };
        """

    @discardableResult
    private func write(
        _ name: String, commands: [String] = ["greet"], code: String = Self.builtIn, into root: URL,
        folder: String? = nil
    ) throws -> URL {
        let folder = root.appending(
            path: folder ?? name.replacing("/", with: "-"), directoryHint: .isDirectory)
        try fm.createDirectory(at: folder.appending(path: "assets"), withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "name": name, "title": name.capitalized,
            "commands": commands.map { ["name": $0, "title": $0, "mode": "no-view"] }
        ]
        try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appending(path: "package.json"))
        for command in commands { try Data(code.utf8).write(to: folder.appending(path: "\(command).js")) }
        try Data("art".utf8).write(to: folder.appending(path: "assets/icon.txt"))
        return folder
    }

    /// As one launch of an app that ships what `app` holds now, clearing what the app would.
    private func launch(clearing: @escaping ([String]) -> Void = { _ in }) async -> RaycastExtensionManager {
        let manager = makeManager()
        manager.onDidUninstall = { [hotKeys, ranking, favorites, visibility, aliases] entryIDs in
            clearing(entryIDs)
            RaycastExtensionCoordinator.removeReferences(
                to: entryIDs, hotKeys: hotKeys, ranking: ranking, favorites: favorites,
                visibility: visibility, aliases: aliases)
        }
        await manager.setEnabled(true)
        return manager
    }

    private func makeManager() -> RaycastExtensionManager {
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: RaycastBundledExtensions(root: app),
            locations: locations, temporaryDirectory: scratch.url, defaults: preferences.defaults)
        manager.start(appIndex: index, coordinator: nil)
        return manager
    }

    private func deploy() -> RaycastBundledExtensions.DeployResult {
        RaycastBundledExtensions(root: app).deploy(into: locations.extensions)
    }

    /// What `greet` of an installed extension left in its storage.
    private func ran(_ name: String, in manager: RaycastExtensionManager) async throws -> String? {
        let owner = try #require(manager.extensionNamed(name))
        await manager.run(owner, command: try #require(owner.command(named: "greet")))
        while manager.running != nil, manager.state != .finished {
            if case .failed(let reason) = manager.state { throw Failure(reason: reason) }
            try await Task.sleep(for: .milliseconds(10))
        }
        await manager.stop()
        guard case .string(let value)? = manager.storage.localStorageValue(extension: name, key: "ran") else {
            return nil
        }
        return value
    }

    private struct Failure: Error { let reason: String }

    private var installed: [String] {
        ((try? fm.contentsOfDirectory(atPath: locations.extensions.path)) ?? []).sorted()
    }

    /// Every file and folder under the install location, with what a write to it would move.
    private func snapshot() throws -> [String: String] {
        var found: [String: String] = [:]
        for path in ["."] + (try fm.subpathsOfDirectory(atPath: locations.extensions.path)) {
            let item = try fm.attributesOfItem(atPath: locations.extensions.appending(path: path).path)
            let changed = (item[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            found[path] = "\(item[.systemFileNumber] ?? "") \(changed) \(item[.posixPermissions] ?? "")"
        }
        return found
    }

    private func trackedVersions() throws -> [String] {
        let data = try Data(contentsOf: locations.storeVersions)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys.sorted()
    }

    private func trackStoreVersion(of names: [String]) {
        let versions = RaycastExtensionVersionStore(fileURL: locations.storeVersions)
        for name in names { versions.record("abc", for: name) }
    }

    /// A shortcut, an alias, a favorite, a hidden row and a visit for each command.
    private func customize(_ entryIDs: String...) {
        for (key, entryID) in zip([kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_J], entryIDs) {
            let shortcut = KeyShortcut(carbonKeyCode: key, carbonModifiers: cmdKey | optionKey)
            hotKeys.setBinding(.combo(shortcut), for: .raycastCommand(entryID: entryID))
            aliases.setAlias("alias\(key)", for: entryID)
            favorites.toggle(
                AppEntry(
                    id: entryID, name: entryID, url: scratch.url, bundleID: nil, kind: .raycastCommand))
            visibility.setItemVisible(false, forKey: entryID)
            ranking.visit(itemKey: entryID, query: nil)
        }
    }

    private func expectCustomized(
        _ entryID: String, _ expected: Bool, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(
            (hotKeys.binding(for: .raycastCommand(entryID: entryID)) != nil) == expected, "shortcut \(entryID)",
            sourceLocation: sourceLocation)
        #expect((aliases.alias(for: entryID) != nil) == expected, "alias \(entryID)", sourceLocation: sourceLocation)
        #expect(
            favorites.keys.contains(entryID) == expected, "favorite \(entryID)", sourceLocation: sourceLocation)
        #expect(
            visibility.isItemVisible(key: entryID) != expected, "hidden \(entryID)", sourceLocation: sourceLocation)
        #expect(ranking.hasRanking(for: entryID) == expected, "ranking \(entryID)", sourceLocation: sourceLocation)
    }

    // MARK: - Deploying

    @Test func scopedUUIDLinkKeepsItsInstalledOwnerR8() async throws {
        let name = "@acme/uuid-generator"
        try write(name, commands: ["greet", "generate"], into: locations.extensions, folder: "acme-uuid-generator")
        let manager = await launch()
        defer { manager.prepareForTermination() }
        for command in ["greet", "bogus"] {
            let url = try #require(URL(string: "raycast://extensions/@acme/uuid-generator/\(command)"))
            let link = try #require(RaycastExtensionDeepLink.parse(url: url))
            #expect(manager.resolve(link)?.0.id == (command == "greet" ? name : nil))
            #expect(!manager.targetsUUIDGenerator(link))
        }
        for path in ["jmaeso/uuid-generator", "uuid-generator"] {
            let url = try #require(URL(string: "raycast://extensions/\(path)/generate"))
            let link = try #require(RaycastExtensionDeepLink.parse(url: url))
            #expect(manager.targetsUUIDGenerator(link))
            #expect(manager.resolve(link)?.0.id == nil)
        }
    }

    @Test func imageMigrationKeepsReferencesE18() async throws {
        let name = "sips"
        let id = "raycast-extension:sips/convert"
        let shipped = try #require(RaycastBundledExtensions.app.imageModification)
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        try fm.copyItem(at: shipped.directory, to: app.appending(path: name))
        let old = try write(name, commands: shipped.manifest.commands.map(\.name), code: Self.users, into: locations.extensions)
        try Data("old".utf8).write(to: old.appending(path: ".tinycast-bundled"))
        customize(id)
        let icon = RaycastExtensionAppearance(symbol: "star")
        RaycastExtensionAppearanceStore(defaults: preferences.defaults).set(icon, for: name)
        let storage = RaycastExtensionStorage(directory: locations.storage)
        storage.setPreference(extension: name, key: "imageResultHandling", value: .string("replaceOriginal"))
        storage.flush()
        let manager = await launch()
        defer { manager.prepareForTermination() }
        #expect(!fm.fileExists(atPath: old.appending(path: "convert.js").path))
        #expect(deploy().deployed.isEmpty)
        expectCustomized(id, true)
        #expect(manager.appearances.appearance(for: name) == icon)
        #expect(manager.storage.preference(extension: name, key: "imageResultHandling") == .string("replaceOriginal"))
        let approvals = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try approvals.approveImage(true)
        manager.syncNativeApprovals(approvals)
        manager.syncNativeApprovals(approvals)
        #expect(index.apps.filter { $0.id == id }.count == 1)
        await manager.setEnabled(false)
        #expect(index.apps.filter { $0.id == id }.count == 1)
        #expect(manager.storage.localStorageValue(extension: name, key: "ran") == nil)
    }

    @Test func safariMigrationKeepsReferencesR18() async throws {
        let name = "safari"
        let id = "raycast-extension:safari/cloud-tabs"
        let shipped = try #require(RaycastBundledExtensions.app.safari)
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        try fm.copyItem(at: shipped.directory, to: app.appending(path: name))
        let old = try write(name, commands: shipped.manifest.commands.map(\.name), code: Self.users, into: locations.extensions)
        try Data("old".utf8).write(to: old.appending(path: ".tinycast-bundled"))
        customize(id)
        let icon = RaycastExtensionAppearance(symbol: "star")
        RaycastExtensionAppearanceStore(defaults: preferences.defaults).set(icon, for: name)
        let storage = RaycastExtensionStorage(directory: locations.storage)
        storage.setPreference(extension: name, key: "safariAppIdentifier", value: .string("Safari Technology Preview"))
        storage.setLocalStorage(extension: name, key: "bookmarkTagColor", value: .string(#"{"News":"Green"}"#))
        storage.flush()
        let manager = await launch()
        defer { manager.prepareForTermination() }
        #expect(!fm.fileExists(atPath: old.appending(path: "cloud-tabs.js").path))
        #expect(deploy().deployed.isEmpty)
        expectCustomized(id, true)
        #expect(manager.appearances.appearance(for: name) == icon)
        #expect(manager.storage.preference(extension: name, key: "safariAppIdentifier") == .string("Safari Technology Preview"))
        #expect(manager.storage.localStorageValue(extension: name, key: "bookmarkTagColor") == .string(#"{"News":"Green"}"#))
        let approvals = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try approvals.approveSafari(true)
        manager.syncNativeApprovals(approvals)
        manager.syncNativeApprovals(approvals)
        #expect(index.apps.filter { $0.id == id }.count == 1)
        await manager.setEnabled(false)
        #expect(index.apps.filter { $0.id == id }.count == 1)
        #expect(manager.storage.localStorageValue(extension: name, key: "ran") == nil)
    }

    @Test func speedtestMigrationKeepsReferencesR14() async throws {
        let name = "speedtest"
        let id = "raycast-extension:speedtest/index"
        let shipped = try #require(RaycastBundledExtensions.app.speedtest)
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        try fm.copyItem(at: shipped.directory, to: app.appending(path: name))
        let old = try write(name, commands: ["index", "history"], code: Self.users, into: locations.extensions)
        try Data("old".utf8).write(to: old.appending(path: ".tinycast-bundled"))
        customize(id)
        let icon = RaycastExtensionAppearance(symbol: "star")
        RaycastExtensionAppearanceStore(defaults: preferences.defaults).set(icon, for: name)
        let storage = RaycastExtensionStorage(directory: locations.storage)
        storage.setPreference(extension: name, key: "historySize", value: .string("10"))
        storage.setLocalStorage(extension: name, key: "speedtest-history:legacy", value: .string("unknown"))
        storage.flush()
        let manager = await launch()
        defer { manager.prepareForTermination() }
        #expect(!fm.fileExists(atPath: old.appending(path: "index.js").path))
        #expect(deploy().deployed.isEmpty)
        expectCustomized(id, true)
        #expect(manager.appearances.appearance(for: name) == icon)
        #expect(manager.storage.preference(extension: name, key: "historySize") == .string("10"))
        #expect(manager.storage.localStorageValue(extension: name, key: "speedtest-history:legacy") == .string("unknown"))
        let approvals = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try approvals.approveSpeedtest(true)
        manager.syncNativeApprovals(approvals)
        manager.syncNativeApprovals(approvals)
        #expect(index.apps.filter { $0.id == id }.count == 1)
        await manager.setEnabled(false)
        #expect(index.apps.filter { $0.id == id }.count == 1)
        #expect(manager.storage.localStorageValue(extension: name, key: "ran") == nil)
    }

    @Test func uuidMigrationKeepsReferencesAndNeverRunsOldJSR8() async throws {
        let name = "uuid-generator"
        let id = "raycast-extension:uuid-generator/generate"
        let shipped = try #require(RaycastBundledExtensions.app.uuidGenerator)
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        try fm.copyItem(at: shipped.directory, to: app.appending(path: name))
        let old = try write(name, commands: shipped.manifest.commands.map(\.name), code: Self.users, into: locations.extensions)
        try Data("old".utf8).write(to: old.appending(path: ".tinycast-bundled"))
        customize(id)
        let icon = RaycastExtensionAppearance(symbol: "star")
        RaycastExtensionAppearanceStore(defaults: preferences.defaults).set(icon, for: name)
        let storage = RaycastExtensionStorage(directory: locations.storage)
        storage.setPreference(extension: name, key: "upperCaseLetters", value: .bool(true))
        storage.setLocalStorage(extension: name, key: "uuidHistory", value: .string("[]"))
        storage.flush()
        let manager = await launch()
        defer { manager.prepareForTermination() }
        #expect(!fm.fileExists(atPath: old.appending(path: "generate.js").path))
        #expect(deploy().deployed.isEmpty)
        expectCustomized(id, true)
        #expect(manager.appearances.appearance(for: name) == icon)
        #expect(manager.storage.preference(extension: name, key: "upperCaseLetters") == .bool(true))
        #expect(manager.storage.localStorageValue(extension: name, key: "uuidHistory") == .string("[]"))
        let url = try #require(URL(string: "raycast://extensions/jmaeso/uuid-generator/generate"))
        let link = try #require(RaycastExtensionDeepLink.parse(url: url))
        #expect(manager.resolve(link) == nil)
        let approvals = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try approvals.approveUUID(true)
        manager.syncNativeApprovals(approvals)
        let (owner, command) = try #require(manager.resolve(link))
        #expect(command.name == "generate")
        #expect(DeepLinkConsentPolicy.requiresConsent(.raycastCommand(entryID: id), input: link.consentInput))
        #expect(index.apps.filter { $0.id == id }.count == 1)
        manager.setShowsInLauncher(false)
        #expect(index.apps.filter { $0.id == id }.count == 1)
        await manager.run(owner, command: command, arguments: ["numberOfUUIDsToGenerate": "2abc"])
        try await waitForUUID(manager)
        guard case .failed = manager.state else { Issue.record("Accepted invalid count"); return }
        #expect(try await manager.storage.uuidHistory().isEmpty)
        await manager.run(owner, command: command, arguments: ["numberOfUUIDsToGenerate": "2"])
        try await waitForUUID(manager)
        let history = try await manager.storage.uuidHistory()
        #expect(history.count == 2)
        #expect(history.allSatisfy { $0.uuid == $0.uuid.uppercased() && $0.type == "uuidV4" })
        #expect(manager.storage.localStorageValue(extension: name, key: "ran") == nil)
        let scopedURL = try #require(URL(string: "raycast://extensions/@acme/uuid-generator/generate"))
        let scoped = try #require(RaycastExtensionDeepLink.parse(url: scopedURL))
        #expect(!manager.targetsUUIDGenerator(scoped))
        #expect(manager.resolve(scoped) == nil)
        let view = try #require(owner.command(named: "viewHistory"))
        await manager.run(owner, command: view)
        try await waitForUUID(manager)
        await manager.setEnabled(false)
        #expect(manager.isRunningViewCommand)
        #expect(manager.resolve(link)?.1.name == "generate")
    }

    @Test(arguments: [false, true])
    func cancelledBatchNeverDeliversR8R9(_ revoke: Bool) async throws {
        let shipped = try #require(RaycastBundledExtensions.app.uuidGenerator)
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        try fm.copyItem(at: shipped.directory, to: app.appending(path: "uuid-generator"))
        let manager = await launch()
        defer { manager.prepareForTermination() }
        let approvals = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try approvals.approveUUID(true)
        manager.syncNativeApprovals(approvals)
        let url = try #require(URL(string: "raycast://extensions/jmaeso/uuid-generator/generate"))
        let link = try #require(RaycastExtensionDeepLink.parse(url: url))
        let (owner, command) = try #require(manager.resolve(link))
        manager.deliverIdentifiers = { _, _, _ in Issue.record("Cancelled batch delivered") }
        let arguments = ["numberOfUUIDsToGenerate": "10000"]
        await manager.run(owner, command: command, arguments: arguments)
        try #require(manager.state == .launching)
        if revoke {
            try approvals.approveUUID(false)
            manager.syncNativeApprovals(approvals)
            #expect(manager.resolve(link) == nil)
            await manager.run(owner, command: command)
        } else {
            await manager.stop()
        }
        #expect(manager.state == .idle)
        // Let a separate helper finish a full batch without replacing the cancelled session.
        let other = try ScratchDirectory()
        let control = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: other.url), bundled: .app,
            locations: RaycastExtensionLocations(root: other.url), temporaryDirectory: other.url,
            defaults: preferences.defaults)
        defer { control.prepareForTermination() }
        let grant = NativeExtensionStore(root: other.url) { _ in "unused" }
        try grant.approveUUID(true)
        control.syncNativeApprovals(grant)
        control.deliverIdentifiers = { _, _, _ in }
        let (otherOwner, otherCommand) = try #require(control.resolve(link))
        await control.run(otherOwner, command: otherCommand, arguments: arguments)
        try await waitForUUID(control)
        #expect(try await control.storage.uuidHistory().count == 10000)
        #expect(manager.state == .idle)
        #expect(try await manager.storage.uuidHistory().isEmpty)
    }

    private func waitForUUID(_ manager: RaycastExtensionManager) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while manager.state == .launching && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(manager.state != .launching)
    }

    @Test("E1: turning the feature on installs what the app ships, and its commands run")
    func deploysAndRuns() async throws {
        try write("hello", into: app)
        let manager = await launch()
        #expect(installed == ["hello"])
        #expect(index.apps.filter { $0.kind == .raycastCommand }.map(\.id) == ["raycast-extension:hello/greet"])
        #expect(try await ran("hello", in: manager) == "built-in")
    }

    @Test("E2: the store's copy is replaced; only what the built-in one lacks is cleared")
    func replacesStoreCopy() async throws {
        try write("hello", commands: ["greet", "old"], code: Self.users, into: locations.extensions)
        trackStoreVersion(of: ["hello", "other"])
        let storage = RaycastExtensionStorage(directory: locations.storage)
        storage.setPreference(extension: "hello", key: "token", value: .string("kept"))
        storage.flush()
        try write("hello", into: app)

        customize("raycast-extension:hello/greet", "raycast-extension:hello/old")
        var cleared: [String] = []
        let icon = RaycastExtensionAppearance(symbol: "star")
        RaycastExtensionAppearanceStore(defaults: preferences.defaults).set(icon, for: "hello")
        let manager = await launch { cleared += $0 }
        #expect(cleared == ["raycast-extension:hello/old"])
        expectCustomized("raycast-extension:hello/greet", true)
        expectCustomized("raycast-extension:hello/old", false)
        #expect(manager.storage.preference(extension: "hello", key: "token") == .string("kept"))
        #expect(manager.appearances.appearance(for: "hello") == icon)
        #expect(try trackedVersions() == ["other"])
        #expect(!fm.fileExists(atPath: hello.appending(path: "old.js").path))
        #expect(try await ran("hello", in: manager) == "built-in")
    }

    @Test("E3: an unchanged extension is not written again")
    func unchangedIsLeftAlone() async throws {
        try write("hello", into: app)
        _ = await launch()
        let before = try snapshot()
        var cleared: [String] = []
        _ = await launch { cleared += $0 }
        #expect(try snapshot() == before)
        #expect(cleared.isEmpty)
    }

    @Test("a folder Finder looked into is still the same version")
    func ignoresFinderFiles() throws {
        try write("hello", into: app)
        _ = deploy()
        try Data("x".utf8).write(to: app.appending(path: "hello/assets/.DS_Store"))
        #expect(deploy() == .init())
    }

    @Test("E4: an extension may delete its own asset, but not lose a file it runs from")
    func ownChangesSurvive() throws {
        try write("hello", into: app)
        #expect(deploy().deployed == ["hello"])
        let asset = hello.appending(path: "assets/icon.txt")
        try fm.removeItem(at: asset)
        #expect(deploy() == .init())
        #expect(!fm.fileExists(atPath: asset.path))

        for file in ["greet.js", "package.json"] {
            try fm.removeItem(at: hello.appending(path: file))
            #expect(deploy().deployed == ["hello"], "\(file)")
            #expect(fm.fileExists(atPath: hello.appending(path: file).path), "\(file)")
        }
    }

    @Test("E5: changed content, or only a changed execute bit, deploys again")
    func changesDeployAgain() throws {
        let source = try write("hello", into: app)
        _ = deploy()
        try Data("new art".utf8).write(to: source.appending(path: "assets/icon.txt"))
        #expect(deploy().deployed == ["hello"])
        #expect(try String(contentsOf: hello.appending(path: "assets/icon.txt"), encoding: .utf8) == "new art")

        let tool = source.appending(path: "assets/icon.txt").path
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool)
        #expect(deploy().deployed == ["hello"])
        #expect(fm.isExecutableFile(atPath: hello.appending(path: "assets/icon.txt").path))
        #expect(deploy() == .init())
    }

    // MARK: - No longer shipped

    @Test("E6: one the app stopped shipping goes with its shortcuts, and its data stays")
    func retiresWhatIsNoLongerShipped() async throws {
        try write("hello", into: app)
        try write("other", code: Self.users, into: locations.extensions)
        let icon = RaycastExtensionAppearance(symbol: "star")
        let first = await launch()
        for name in ["hello", "other"] {
            first.storage.setPreference(extension: name, key: "token", value: .string(name))
            first.setAppearance(icon, for: name)
            first.setBackgroundEnabled(true, extension: name, command: "greet")
        }
        first.prepareForTermination()
        customize("raycast-extension:hello/greet", "raycast-extension:other/greet")

        try fm.removeItem(at: app.appending(path: "hello"))
        var cleared: [String] = []
        let next = await launch { cleared += $0 }
        #expect(installed == ["other"])
        #expect(cleared == ["raycast-extension:hello/greet"])
        expectCustomized("raycast-extension:hello/greet", false)
        expectCustomized("raycast-extension:other/greet", true)
        #expect(next.storage.preference(extension: "hello", key: "token") == .string("hello"))
        #expect(next.appearances.appearance(for: "hello") == nil)
        #expect(next.appearances.appearance(for: "other") == icon)
        #expect(!next.backgroundInfo(extension: "hello", command: "greet").backgroundEnabled)
        #expect(next.backgroundInfo(extension: "other", command: "greet").backgroundEnabled)
    }

    @Test("E7: an app without the folder at all changes nothing")
    func noFolderInTheApp() throws {
        try write("hello", into: app)
        _ = deploy()
        let before = try snapshot()
        try fm.removeItem(at: app)
        #expect(deploy() == .init())
        #expect(RaycastBundledExtensions.none.deploy(into: locations.extensions) == .init())
        #expect(try snapshot() == before)
    }

    @Test("E23: a copy under a name that shares its data makes way", arguments: ["@hello", "Hello"])
    func replacesCopiesUnderSimilarNames(_ name: String) async throws {
        try write(name, code: Self.users, into: locations.extensions)
        let storage = RaycastExtensionStorage(directory: locations.storage)
        storage.setPreference(extension: name, key: "token", value: .string("kept"))
        storage.flush()
        let support = locations.support(for: name)
        try fm.createDirectory(at: support, withIntermediateDirectories: true)
        try write("hello", into: app)
        customize("raycast-extension:\(name)/greet")

        var cleared: [String] = []
        let manager = await launch { cleared += $0 }
        #expect(manager.installed.map(\.manifest.name) == ["hello"])
        #expect(installed.count == 1)
        #expect(cleared == ["raycast-extension:\(name)/greet"])
        expectCustomized("raycast-extension:\(name)/greet", false)
        // It reads the same files under the new name, so nothing of them is a leftover.
        let roots = RaycastExtensionCleanup.Roots(
            temp: scratch.url, support: locations.support, data: locations.storage)
        #expect(RaycastExtensionCleanup.clean(installed: ["hello"], in: roots).isEmpty)
        #expect(fm.fileExists(atPath: support.path))
        #expect(manager.storage.preference(extension: "hello", key: "token") == .string("kept"))
        #expect(try await ran("hello", in: manager) == "built-in")
    }

    // MARK: - Failing

    @Test("E13: one that cannot be copied keeps its old version, and the other still deploys")
    func oneFailureStopsNothingElse() async throws {
        try write("hello", code: Self.users, into: locations.extensions)
        try write("@hello", code: Self.users, into: locations.extensions)
        trackStoreVersion(of: ["hello", "third"])
        try write("third", into: locations.extensions)
        let broken = try write("hello", into: app).appending(path: "assets").path
        try write("other", into: app)
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: broken)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: broken) }

        let result = deploy()
        #expect(result.failed == ["Hello"])
        #expect(result.deployed == ["other"])
        #expect(result.retired == .init())
        #expect(installed == ["@hello", "hello", "other", "third"])

        let manager = await launch()
        #expect(try await ran("hello", in: manager) == "user's")
        #expect(try await ran("other", in: manager) == "built-in")
        #expect(manager.updatable.map(\.name) == ["third"], "the store has nothing to offer a built-in one")
    }

    // MARK: - Installing over it

    private func expectBuiltIn(_ error: (any Error)?) {
        guard case RaycastExtensionCatalog.InstallError.builtIn? = error else {
            Issue.record("expected builtIn, got \(String(describing: error))")
            return
        }
    }

    @Test("E8: a folder with its name is refused", arguments: ["hello", "@Hello"])
    func refusesFolder(_ name: String) async throws {
        try write("hello", into: app)
        let manager = await launch()
        let before = try snapshot()
        let folder = try write(name, code: Self.users, into: scratch.url, folder: "picked")
        expectBuiltIn(await #expect(throws: (any Error).self) { try await manager.install(from: folder) })
        #expect(try snapshot() == before)
    }

    @Test("E9: GitHub source with its name is refused before a package manager runs")
    func refusesGitHubSource() async throws {
        try write("hello", into: app)
        let tools = scratch.url.appending(path: "tools", directoryHint: .isDirectory)
        try fm.createDirectory(at: tools, withIntermediateDirectories: true)
        let mark = scratch.url.appending(path: "npm-ran")
        for tool in ["npm", "node"] {
            let file = tools.appending(path: tool)
            try Data("#!/bin/sh\ntouch '\(mark.path)'\n".utf8).write(to: file)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        func install(excluding bundled: RaycastBundledExtensions) async throws {
            let installer = RaycastExtensionInstaller(
                directory: locations.extensions, excluding: bundled, client: Self.fixtureClient(),
                packageManager: .npm, additionalSearchPaths: [tools.path])
            let source = try #require(RaycastExtensionGitHubSource("someone/hello"))
            _ = try await installer.install(source, onProgress: { _ in })
        }
        let error = await #expect(throws: (any Error).self) {
            try await install(excluding: RaycastBundledExtensions(root: app))
        }
        expectBuiltIn(error)
        #expect(!fm.fileExists(atPath: mark.path))
        // The same download does reach npm when nothing stops it.
        try? await install(excluding: .none)
        #expect(fm.fileExists(atPath: mark.path))
    }

    @Test("E10: the store's copy is refused")
    func refusesStoreListing() async throws {
        try write("hello", into: app)
        let installer = RaycastExtensionInstaller(
            directory: locations.extensions, excluding: RaycastBundledExtensions(root: app),
            client: Self.fixtureClient(zip: try zipped(write("hello", code: Self.users, into: scratch.url))))
        let listing = RaycastExtensionListing(
            id: "1", name: "hello", title: "Hello", summary: "", author: "a", lightIconURL: nil,
            darkIconURL: nil, commandCount: 1, downloadCount: nil,
            downloadURL: try #require(URL(string: "https://fixture.test/hello.zip")), commitSHA: nil)
        expectBuiltIn(
            await #expect(throws: (any Error).self) { try await installer.install(listing, onProgress: { _ in }) })
        #expect(installed.isEmpty)
    }

    @Test("E10, E11: an import refuses it and still brings in the rest of the batch")
    func importsTheRest() async throws {
        try write("hello", into: app)
        let manager = await launch()
        let raycast = scratch.url.appending(path: "raycast", directoryHint: .isDirectory)
        for name in ["hello", "other"] { try write(name, code: Self.users, into: raycast) }
        let failed = await manager.importAllFromRaycast(RaycastExtensionCatalog.importableFromRaycast(in: [raycast]))
        #expect(failed == ["Hello"])
        #expect(try await ran("hello", in: manager) == "built-in")
        #expect(try await ran("other", in: manager) == "user's")
    }

    // MARK: - What Settings offers

    @Test("E12: a store row for a built-in extension has nothing to install")
    func storeRow() throws {
        try write("hello", into: app)
        let bundled = RaycastBundledExtensions(root: app)
        func state(_ name: String, wasInstalled: Bool = false) -> RaycastExtensionStoreInstallState {
            RaycastExtensionStoreInstallState(
                isBuiltIn: bundled.contains(name), justInstalled: false, progress: nil, failure: nil,
                wasInstalled: wasInstalled)
        }
        #expect(state("hello") == .builtIn)
        #expect(state("hello", wasInstalled: true) == .builtIn)
        #expect(state("other") == .idle)
        #expect(state("other", wasInstalled: true) == .alreadyInstalled)
    }

    @Test("E12: the import list leaves built-in extensions out")
    func importCandidates() throws {
        try write("hello", into: app)
        let raycast = scratch.url.appending(path: "raycast", directoryHint: .isDirectory)
        for name in ["hello", "other", "third"] { try write(name, into: raycast) }
        let offered = RaycastExtensionLibrary.importCandidates(
            from: RaycastExtensionCatalog.importableFromRaycast(in: [raycast]), installed: ["hello", "third"],
            excluding: RaycastBundledExtensions(root: app))
        #expect(offered.map(\.installed.manifest.name) == ["other", "third"])
        #expect(offered.map(\.isInstalled) == [false, true])
    }

    @Test("E14, E15: Settings asking to remove a built-in extension changes nothing")
    func cannotBeRemoved() async throws {
        try write("hello", into: app)
        try write("other", into: locations.extensions)
        var cleared: [String] = []
        let manager = await launch { cleared += $0 }
        #expect(manager.isBuiltIn("hello"))
        #expect(!manager.isBuiltIn("other"))
        for name in ["hello", "other"] {
            manager.storage.setPreference(extension: name, key: "token", value: .string("kept"))
            _ = try await manager.perform(
                .uninstall(name), settings: AppSettings(defaults: preferences.defaults), report: { _ in })
        }
        #expect(installed == ["hello"])
        #expect(manager.installed.map(\.manifest.name) == ["hello"])
        #expect(manager.storage.preference(extension: "hello", key: "token") == .string("kept"))
        #expect(cleared == ["raycast-extension:other/greet"])
    }

    @Test("E16: nothing is deployed while the feature is off")
    func offDeploysNothing() async throws {
        try write("hello", into: app)
        let manager = makeManager()
        await manager.setEnabled(false)
        await manager.refresh()
        #expect(!fm.fileExists(atPath: locations.extensions.path))
    }

    // MARK: - A network of fixtures

    private func zipped(_ folder: URL) throws -> Data {
        let archive = scratch.url.appending(path: "hello.zip")
        let ditto = try Process.run(
            URL(filePath: "/usr/bin/ditto"), arguments: ["-c", "-k", "--keepParent", folder.path, archive.path])
        ditto.waitUntilExit()
        return try Data(contentsOf: archive)
    }

    private static func fixtureClient(zip: Data = Data()) -> RaycastExtensionStoreClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ExtensionFixture.self]
        configuration.httpAdditionalHeaders = ["X-Fixture-Zip": zip.base64EncodedString()]
        return RaycastExtensionStoreClient(session: URLSession(configuration: configuration))
    }
}

/// One GitHub repository holding `hello`'s source, and whatever zip the session carries.
private final class ExtensionFixture: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body =
            switch request.url?.host() {
            case "api.github.com":
                Data(#"{"tree":[{"path":"package.json","type":"blob","sha":"1","mode":"100644"}]}"#.utf8)
            case "raw.githubusercontent.com":
                Data(#"{"name":"hello","title":"Hello","commands":[{"name":"greet","title":"Greet"}]}"#.utf8)
            default:
                Data(base64Encoded: request.value(forHTTPHeaderField: "X-Fixture-Zip") ?? "") ?? Data()
            }
        client?.urlProtocol(self, didReceive: URLResponse(), cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
