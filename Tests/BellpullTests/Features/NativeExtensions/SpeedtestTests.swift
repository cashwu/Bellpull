import BellpullKit
import CryptoKit
import Foundation
import Testing
@testable import Bellpull

@MainActor
struct SpeedtestTests {
    @Test func independentApproval() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("speedtest")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try store.approveUUID(true)
        manager.syncNativeApprovals(store)
        let url = try #require(URL(string: "raycast://extensions/tonka3000/speedtest/history"))
        let link = try #require(RaycastExtensionDeepLink.parse(url: url))
        #expect(manager.resolve(link) == nil)
        try store.approveSpeedtest(true)
        store.reload()
        manager.syncNativeApprovals(store)
        let (owner, command) = try #require(manager.resolve(link))
        #expect(owner.bundleURL(for: command) == nil)
        #expect(owner.manifest.commands.count == 2)
        let test = try #require(owner.command(named: "index"))
        await manager.run(owner, command: test)
        #expect(manager.state == .failed(String(localized: "Live speed tests are unavailable pending licensing review.")))
        #expect(!store.acceptedSpeedtest(SpeedtestCLI.version))
        try store.acceptSpeedtest("old")
        #expect(!store.acceptedSpeedtest(SpeedtestCLI.version))
        try store.acceptSpeedtest(SpeedtestCLI.version)
        let reloaded = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        #expect(reloaded.acceptedSpeedtest(SpeedtestCLI.version))
        let consent = scratch.url.appending(path: "speedtest-consent")
        let stale = try Data(contentsOf: consent)
        try store.approveSpeedtest(false)
        try store.approveSpeedtest(true)
        try stale.write(to: consent)
        reloaded.reload()
        #expect(!reloaded.acceptedSpeedtest(SpeedtestCLI.version))
        #expect(store.canRunUUID())
    }

    private func wait(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    @Test func legacyHistoryWithRaycastOff() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("speed-history")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try store.approveSpeedtest(true)
        manager.syncNativeApprovals(store)
        let owner = try #require(manager.extensionNamed("speedtest"))
        let history = try #require(owner.command(named: "history"))
        let storage = manager.storage
        for i in 1...3 {
            let row = #"{"id":"\#(i)","date":"2026-01-0\#(i)T00:00:00.000Z","download":11682098,"upload":250000,"ping":2.167,"jitter":1,"packetLoss":0,"isp":"ISP","url":"https://www.speedtest.net/result/c/test","server":"Server \#(i)"}"#
            storage.setLocalStorage(extension: "speedtest", key: "speedtest-history:\(i)", value: .string(row))
        }
        storage.setPreference(extension: "speedtest", key: "historySize", value: .string("custom"))
        storage.setPreference(extension: "speedtest", key: "historyCustomSize", value: .string(""))
        await manager.run(owner, command: history)
        try await wait { manager.state != .launching }
        #expect(manager.state == .failed(String(localized: "Check Speedtest settings. Use 1–1000 tests and 0–3650 days.")))
        storage.setPreference(extension: "speedtest", key: "historyCustomSize", value: .string("2"))
        storage.flush()
        await manager.run(owner, command: history)
        try await wait { manager.state != .launching }
        guard case .rendered(let tree) = manager.state else { Issue.record("History unavailable"); return }
        let screen = RaycastExtensionScreen(tree: tree, query: "")
        #expect(screen.items.count == 2)
        let latest = try Date.ISO8601FormatStyle().parse("2026-01-03T00:00:00Z")
        let local = latest.formatted(date: .abbreviated, time: .shortened)
        #expect(screen.items.first?.node.string("subtitle") == "\(local) · ISP · Server 3")
        #expect(storage.localStorageValue(extension: "speedtest", key: "speedtest-history:1") == nil)
        let actions = RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: 0))
        var copied: String?
        var opened: URL?
        manager.copySpeedSummary = { copied = $0 }
        manager.openSpeedResult = { opened = $0 }
        manager.dispatch(handler: try #require(actions.first { $0.handler == "copy:0" }?.handler))
        manager.dispatch(handler: try #require(actions.first { $0.handler == "open:0" }?.handler))
        #expect(copied == "↓ \(93.46.formatted()) Mbps  ↑ 2 Mbps  ·  \(2.2.formatted()) ms")
        #expect(opened?.absoluteString == "https://www.speedtest.net/result/c/test")
        let delete = try #require(actions.first { $0.handler == "delete:0" }?.handler)
        manager.dispatch(handler: delete)
        try await wait { manager.state != .rendered(tree) }
        #expect(storage.localStorageValue(extension: "speedtest", key: "speedtest-history:3") == nil)
        #expect(storage.localStorageValue(extension: "speedtest", key: "speedtest-history:2") != nil)
        storage.setLocalStorage(extension: "speedtest", key: "speedtest-history:broken", value: .string("bad"))
        storage.setLocalStorage(extension: "speedtest", key: "other", value: .string("keep"))
        var confirmations = 0
        manager.confirmClearSpeedtest = { confirmations += 1; return confirmations == 2 }
        manager.dispatch(handler: "clear:0")
        try await wait { confirmations == 1 }
        #expect(storage.allLocalStorage(extension: "speedtest").count == 3)
        manager.dispatch(handler: "clear:0")
        try await wait { storage.localStorageValue(extension: "speedtest", key: "speedtest-history:2") == nil }
        #expect(storage.allLocalStorage(extension: "speedtest") == ["other": .string("keep")])
        try store.approveSpeedtest(false)
        manager.syncNativeApprovals(store)
        #expect(manager.state == .idle)
        #expect(manager.extensionNamed("speedtest") == nil)
    }

    @Test func isolatedProcessAndConsent() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("speed-run")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try store.approveSpeedtest(true)
        manager.syncNativeApprovals(store)
        let owner = try #require(manager.extensionNamed("speedtest"))
        let command = try #require(owner.command(named: "index"))
        let file = scratch.url.appending(path: "fixture")
        let marker = scratch.url.appending(path: "pid")
        func fixture(_ body: String) throws -> SpeedtestCLI {
            let bytes = Data("#!/bin/sh\necho $$ > '\(marker.path)'\n\(body)\n".utf8)
            try bytes.write(to: file)
            return SpeedtestCLI(fixture: file, digest: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        }
        let event = #"{"type":"result","result":{"id":"abc"},"download":{"bandwidth":125000},"upload":{"bandwidth":250000},"ping":{"latency":10,"jitter":2},"server":{"name":"Test"},"isp":"Local"}"#
        let success = "echo '\(event)'\necho '\(event)'"
        let cli = try fixture(success)
        manager.speedCLI = cli
        var prompts = 0
        manager.requestSpeedConsent = { prompts += 1; return false }
        await manager.run(owner, command: command)
        try await wait { manager.state != .launching }
        #expect(prompts == 1)
        #expect(!FileManager.default.fileExists(atPath: marker.path))
        manager.requestSpeedConsent = { prompts += 1; return true }
        try Data("changed".utf8).write(to: file)
        await manager.run(owner, command: command)
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("title") ==
                String(localized: "Speed test failed. Check the CLI and history settings.")
        }
        #expect(!FileManager.default.fileExists(atPath: marker.path))
        manager.speedCLI = try fixture("echo '{\"type\":\"download\",\"download\":{\"bandwidth\":125000}}'\nexec /bin/sleep 60")
        await manager.run(owner, command: command)
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("title")?.contains("Mbps") == true
        }
        let pid = try #require(Int32(String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        manager.dispatch(handler: "cancel")
        try await wait { kill(pid, 0) != 0 }
        #expect(manager.storage.allLocalStorage(extension: "speedtest").isEmpty)
        manager.speedCLI = try fixture(success + "\nexit 1")
        await manager.run(owner, command: command)
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("title") ==
                String(localized: "Speed test failed. Check the CLI and history settings.")
        }
        #expect(manager.storage.allLocalStorage(extension: "speedtest").isEmpty)
        manager.speedCLI = try fixture(success)
        manager.dispatch(handler: "restart")
        try await wait { manager.storage.allLocalStorage(extension: "speedtest").count == 1 }
        #expect(prompts == 2)
        manager.storage.setPreference(extension: "speedtest", key: "historyRetentionDays", value: .string("3651"))
        await manager.run(owner, command: command)
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            let title = RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("title")
            return title?.contains("Mbps") == true || title == String(localized: "Speed test failed. Check the CLI and history settings.")
        }
        if case .rendered(let tree) = manager.state {
            #expect(RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("title")?.contains("Mbps") == true)
        }
        manager.storage.setPreference(extension: "speedtest", key: "historyRetentionDays", value: .string("0"))
        #expect(try await manager.storage.speedtestHistory(now: Date()) { true }.map(\.id) == ["abc"])
        for (event, title) in [
            (#"{"type":"ping","ping":{"latency":12.04}}"#, "↔ \(12.formatted(.number.precision(.fractionLength(1)))) ms"),
            (#"{"type":"upload","upload":{"bandwidth":250000}}"#, "↑ 2 Mbps")
        ] {
            manager.speedCLI = try fixture("echo '\(event)'\nexec /bin/sleep 60")
            await manager.run(owner, command: command)
            try await wait {
                guard case .rendered(let tree) = manager.state else { return false }
                return RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("title") == title
            }
            let child = try #require(Int32(String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
            let settings = NativeExtensionStore(root: scratch.url) { _ in "unused" }
            try settings.approveSpeedtest(false)
            if title.hasPrefix("↑") { try settings.approveSpeedtest(true) }
            store.reload()
            manager.syncNativeApprovals(store)
            #expect(manager.state == .idle)
            try await wait { kill(child, 0) != 0 }
            #expect(manager.state == .idle)
            #expect(manager.storage.allLocalStorage(extension: "speedtest").count == 1)
            try store.approveSpeedtest(true)
            manager.syncNativeApprovals(store)
        }
    }

    @Test func historyOffStillExpiresAndPreservesUnknownData() async throws {
        let scratch = try ScratchDirectory()
        let storage = RaycastExtensionStorage(directory: scratch.url)
        let row = #"{"id":"old","date":"2026-01-01T00:00:00.000Z","download":125000,"upload":250000,"ping":2,"jitter":1,"isp":"ISP","server":"Test"}"#
        let record = try JSONDecoder().decode(SpeedtestCommand.Result.self, from: Data(row.utf8))
        let now = try #require(record.timestamp).addingTimeInterval(86400)
        storage.setLocalStorage(extension: "speedtest", key: "speedtest-history:old", value: .string(row))
        storage.setLocalStorage(extension: "speedtest", key: "speedtest-history:unknown", value: .string("bad"))
        storage.setPreference(extension: "speedtest", key: "historySize", value: .string("0"))
        storage.setPreference(extension: "speedtest", key: "historyRetentionDays", value: .string("3651"))
        await #expect(throws: SpeedtestHistory.Failure.self) {
            try await storage.speedtestHistory(now: now) { true }
        }
        storage.setPreference(extension: "speedtest", key: "historyRetentionDays", value: .string("1"))
        #expect(try await storage.speedtestHistory(now: now.addingTimeInterval(-1)) { true } == [record])
        #expect(try await storage.speedtestHistory(now: now) { true }.isEmpty)
        #expect(try await storage.speedtestHistory(now: now, saving: record) { true }.isEmpty)
        #expect(storage.localStorageValue(extension: "speedtest", key: "speedtest-history:unknown") == .string("bad"))
    }

    @Test func limitsAndLinks() throws {
        let json = #"{"id":"x","date":"2026-01-01T00:00:00.000Z","download":1,"upload":2,"ping":3,"jitter":4,"isp":"test","server":"local","url":"https://www.speedtest.net/result/c/x"}"#
        let values = Dictionary(uniqueKeysWithValues: (1...101).map {
            ("speedtest-history:\($0)", json.replacing("\"x\"", with: "\"\($0)\""))
        })
        func history(_ size: String?, _ custom: String? = nil) throws -> SpeedtestHistory {
            try SpeedtestHistory(values: values, size: size, custom: custom, days: nil, now: Date(), saving: nil, deleting: [])
        }
        #expect(try history(nil).rows.count == 50)
        #expect(try history("10").rows.count == 10)
        #expect(try history("100").rows.count == 100)
        #expect(try history("custom", "1").rows.count == 1)
        #expect(try history("custom", "1000").rows.count == 101)
        for invalid in ["", "0", "1001", "3abc"] {
            #expect(throws: SpeedtestHistory.Failure.self) { try history("custom", invalid) }
        }
        #expect(try history(nil).rows.first?.resultURL?.host() == "www.speedtest.net")
        let bad = json.replacing("www.speedtest.net", with: "www.speedtest.net.example.org")
        #expect(try JSONDecoder().decode(SpeedtestCommand.Result.self, from: Data(bad.utf8)).resultURL == nil)
        #expect(try history("custom").rows.count == 50)
    }
}
