import Foundation
import Testing
@testable import Bellpull

@MainActor
struct UUIDGeneratorTests {
    @Test func approvalIsIndependentAndRevocableR8() throws {
        let scratch = try ScratchDirectory()
        func make() -> NativeExtensionStore {
            NativeExtensionStore(root: scratch.url) { _ in "unused" }
        }
        let settings = make()
        #expect(!settings.uuidApproved)
        try settings.approveUUID(true)
        let main = make()
        #expect(main.uuidApproved)
        try settings.approveUUID(false)
        main.reload()
        #expect(!main.uuidApproved)
    }

    @Test func deletingOneDuplicateKeepsTheOtherAndPreferencesR10() async throws {
        let scratch = try ScratchDirectory()
        let storage = RaycastExtensionStorage(directory: scratch.url)
        let name = "uuid-generator"
        let history = #"[{"uuid":"same","timestamp":"2026-01-01T00:00:00.000Z","type":"uuidV5"},{"uuid":"same","timestamp":"2026-01-02T00:00:00.000Z","type":"uuidV5"}]"#
        storage.setLocalStorage(extension: name, key: "uuidHistory", value: .string(history))
        storage.setPreference(extension: name, key: "defaultAction", value: .string("paste"))
        storage.flush()
        var records = try await storage.uuidHistory()
        try #require(records.count == 2)
        records.removeLast()
        try await storage.saveUUIDHistory(records) { true }
        let again = RaycastExtensionStorage(directory: scratch.url)
        #expect(try await again.uuidHistory().map(\.timestamp) == ["2026-01-01T00:00:00.000Z"])
        #expect(again.preference(extension: name, key: "defaultAction") == .string("paste"))
        await #expect(throws: CocoaError.self) {
            try await again.saveUUIDHistory([]) { false }
        }
        #expect(try await again.uuidHistory() == records)
        try await again.saveUUIDHistory([]) { true }
        #expect(try await again.uuidHistory().isEmpty)
    }

    @Test func brokenHistoryIsNotReplacedR9() async throws {
        let scratch = try ScratchDirectory()
        let storage = RaycastExtensionStorage(directory: scratch.url)
        storage.setLocalStorage(extension: "uuid-generator", key: "uuidHistory", value: .string("bad"))
        await #expect(throws: (any Error).self) { try await storage.uuidHistory() }
        #expect(storage.localStorageValue(extension: "uuid-generator", key: "uuidHistory") == .string("bad"))
    }

    @Test func independentCommandsKeepLegacyIDsR8() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("native-uuid")
        let index = AppIndex(
            ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "rank.json")),
            aliases: AliasStore(defaults: defaults.defaults))
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        manager.start(appIndex: index, coordinator: nil)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        let ids = ["generate", "generateV5", "generateV7", "generateUlid", "generateTypeID",
                   "parseTypeID", "packTypeID", "formatUuid", "viewHistory"].map { "raycast-extension:uuid-generator/" + $0 }
        manager.syncNativeApprovals(store)
        #expect(index.apps.filter { ids.contains($0.id) }.isEmpty)
        try store.approveUUID(true)
        manager.syncNativeApprovals(store)
        manager.syncNativeApprovals(store)
        try #require(index.apps.filter { ids.contains($0.id) }.map(\.id).sorted() == ids.sorted())
        let url = try #require(URL(string: "raycast://extensions/jmaeso/UUID-Generator/bogus"))
        let link = try #require(RaycastExtensionDeepLink.parse(url: url))
        #expect(manager.resolve(link) == nil)
        #expect(manager.targetsUUIDGenerator(link))
        let otherURL = try #require(URL(string: "raycast://extensions/uuid-generator/other/bogus"))
        let other = try #require(RaycastExtensionDeepLink.parse(url: otherURL))
        #expect(!manager.targetsUUIDGenerator(other))
        let entry = try #require(manager.launcherEntry(forEntryID: ids[8]))
        let (owner, command) = try #require(manager.resolve(entry))
        #expect(owner.bundleURL(for: command) == nil)
        manager.storage.setLocalStorage(extension: "uuid-generator", key: "uuidHistory", value:
            .string(#"[{"uuid":"old","timestamp":"2026-01-01T00:00:00.000Z","type":"uuidV4"}]"#))
        await manager.run(owner, command: command)
        let deadline = ContinuousClock.now + .seconds(5)
        while manager.state == .launching && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        guard case .rendered(let tree) = manager.state else { Issue.record("Missing native history"); return }
        let screen = RaycastExtensionScreen(tree: tree, query: "")
        #expect(screen.items.first?.node.string("title") == "old")
        try store.approveUUID(false)
        manager.syncNativeApprovals(store)
        #expect(index.apps.filter { ids.contains($0.id) }.isEmpty)
        #expect(manager.state == .idle)
    }

    @Test func restoredShortcutNeedsIndependentApprovalR8() throws {
        let prefs = try ScratchDefaults("uuid-import")
        let settings = AppSettings(defaults: prefs.defaults, domain: prefs.name)
        let visibility = VisibilityStore(defaults: prefs.defaults)
        let owner = try #require(SetupFeature.owner(of: .raycastCommand(entryID: "raycast-extension:uuid-generator/generate")))
        #expect(owner == .pane(.nativeExtensions))
        #expect(owner.needsSetup(settings: settings, visibility: visibility))
        #expect(!owner.needsSetup(settings: settings, visibility: visibility, uuidApproved: true))
    }

    @Test func deliveryAndHistoryActionsR9R10() async throws {
        let scratch = try ScratchDirectory()
        let prefs = try ScratchDefaults("uuid-delivery")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: prefs.defaults)
        defer { manager.prepareForTermination() }
        let approvals = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try approvals.approveUUID(true)
        manager.syncNativeApprovals(approvals)
        let name = "uuid-generator"
        let owner = try #require(manager.extensionNamed(name))
        var copies = [String]()
        var pastes = [String]()
        manager.deliverIdentifiers = { text, paste, _ in
            if paste { pastes.append(text) } else { copies.append(text) }
        }
        let storage = manager.storage
        let sample = "2ed6657d-e927-568b-95e1-2665a8aea6a2"
        storage.setPreference(extension: name, key: "uuidNamespace", value: .string("6ba7b810-9dad-11d1-80b4-00c04fd430c8"))
        let generate = try #require(owner.command(named: "generateV5"))
        await manager.run(owner, command: generate, arguments: ["name": "www.example.com", "numberOfUUIDsToGenerate": "2"])
        try await until { manager.state == .finished }
        #expect(copies == [sample + "\r\n" + sample])
        storage.setPreference(extension: name, key: "defaultAction", value: .string("paste"))
        await manager.run(owner, command: generate, arguments: ["name": "www.example.com"])
        try await until { manager.state == .finished }
        #expect(pastes == [sample])
        await manager.run(owner, command: generate, arguments: ["name": "x", "numberOfUUIDsToGenerate": "0"])
        try await until { manager.state != .launching }
        #expect(copies.count == 1 && pastes.count == 1)
        let records = ["other", "same", "same"].enumerated().map {
            UUIDHistoryEntry(uuid: $0.element, timestamp: String($0.offset), type: "uuidV5")
        }
        try await storage.saveUUIDHistory(records) { true }
        let view = try #require(owner.command(named: "viewHistory"))
        await manager.run(owner, command: view)
        try await until { manager.state != .launching }
        guard case .rendered(let tree) = manager.state else { Issue.record("Expected history"); return }
        let screen = RaycastExtensionScreen(tree: tree, query: "")
        let actions = RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: 0))
        try #require(actions.count == 4)
        manager.dispatch(handler: try #require(actions[0].handler))
        manager.dispatch(handler: try #require(actions[1].handler))
        #expect(copies.last == "same")
        #expect(pastes.last == "same\r\nsame\r\nother")
        manager.dispatch(handler: try #require(actions[2].handler))
        try await until { manager.state != .rendered(tree) }
        #expect(try await storage.uuidHistory() == Array(records.prefix(2)))
        manager.confirmClearIdentifiers = { true }
        manager.dispatch(handler: try #require(actions[3].handler))
        try await until {
            guard case .rendered(let current) = manager.state else { return false }
            return RaycastExtensionScreen(tree: current, query: "").items.isEmpty
        }
        #expect(try await storage.uuidHistory().isEmpty)
    }

    @Test(arguments: [false, true])
    func damagedStoreSurvivesGenerationAndPreferenceEditR10(_ outer: Bool) async throws {
        let scratch = try ScratchDirectory()
        let prefs = try ScratchDefaults("uuid-corrupt")
        let locations = RaycastExtensionLocations(root: scratch.url)
        let file = locations.storage.appending(path: "uuid-generator.json")
        try FileManager.default.createDirectory(at: locations.storage, withIntermediateDirectories: true)
        let original = Data((outer ? "invalid" : #"{"localStorage":{"uuidHistory":{"string":{"_0":"bad"}}}}"#).utf8)
        try original.write(to: file)
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: locations, temporaryDirectory: scratch.url, defaults: prefs.defaults)
        defer { manager.prepareForTermination() }
        let approvals = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try approvals.approveUUID(true)
        manager.syncNativeApprovals(approvals)
        let owner = try #require(manager.extensionNamed("uuid-generator"))
        let command = try #require(owner.command(named: "generate"))
        manager.deliverIdentifiers = { _, _, _ in Issue.record("Delivered despite damaged history") }
        await manager.run(owner, command: command)
        try await until { manager.state != .launching }
        guard case .failed = manager.state else { Issue.record("Expected failure"); return }
        #expect(try Data(contentsOf: file) == original)
        var reported = false
        manager.storage.onUUIDStorageFailure = { reported = true }
        manager.storage.setPreference(extension: "uuid-generator", key: "defaultAction", value: .string("paste"))
        manager.storage.flush()
        #expect(reported)
        #expect(try Data(contentsOf: file) == original)
    }

    private func until(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }
}
