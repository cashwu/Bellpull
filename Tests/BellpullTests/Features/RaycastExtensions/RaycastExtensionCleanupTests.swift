import Foundation
import Testing

@testable import Bellpull

@MainActor
struct RaycastExtensionCleanupTests {
    static func expect(
        _ condition: Bool, _ label: String, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(condition, "\(label)", sourceLocation: sourceLocation)
    }

    // MARK: - Fixtures

    /// `Roots` is injected, so `Bundle.main` — the real install — is never consulted.
    static func makeRoots() -> (RaycastExtensionCleanup.Roots, URL) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ext-cleanup-test-\(UUID().uuidString)", isDirectory: true)
        let roots = RaycastExtensionCleanup.Roots(
            temp: base.appendingPathComponent("temp", isDirectory: true),
            support: base.appendingPathComponent("support", isDirectory: true),
            data: base.appendingPathComponent("data", isDirectory: true))
        for url in [roots.temp, roots.support, roots.data] {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return (roots, base)
    }

    static func makeDirectory(_ parent: URL, _ name: String, bytes: Int = 1024) {
        let url = parent.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? Data(repeating: 0, count: bytes).write(to: url.appendingPathComponent("payload.bin"))
    }

    static func makeFile(_ parent: URL, _ name: String, bytes: Int = 512) {
        try? Data(repeating: 0, count: bytes).write(to: parent.appendingPathComponent(name))
    }

    static func exists(_ url: URL, _ name: String) -> Bool {
        FileManager.default.fileExists(atPath: url.appendingPathComponent(name).path)
    }

    // MARK: - Cases

    /// A workspace is ours by name. Anything else in the temp root belongs to somebody else.
    @Test static func sweepTakesOnlyOurWorkspaces() {
        let (roots, base) = makeRoots()
        defer { try? FileManager.default.removeItem(at: base) }

        makeDirectory(roots.temp, "\(RaycastExtensionCleanup.workspacePrefix)ABC123")
        makeDirectory(roots.temp, "\(RaycastExtensionCleanup.workspacePrefix)DEF456")
        makeDirectory(roots.temp, "keep-me")
        makeFile(roots.temp, "unrelated.txt")

        RaycastExtensionCleanup.sweepWorkspaces(in: roots.temp)

        expect(!exists(roots.temp, "\(RaycastExtensionCleanup.workspacePrefix)ABC123"), "a stale workspace is swept")
        expect(!exists(roots.temp, "\(RaycastExtensionCleanup.workspacePrefix)DEF456"), "every stale workspace is swept")
        expect(exists(roots.temp, "keep-me"), "another app's directory survives")
        expect(exists(roots.temp, "unrelated.txt"), "an unrelated file survives")
    }

    /// The installed set is the authority: what it names is kept, everything else is a leftover.
    @Test static func cleanTakesOnlyOrphans() {
        let (roots, base) = makeRoots()
        defer { try? FileManager.default.removeItem(at: base) }

        makeDirectory(roots.support, "kill-process")
        makeDirectory(roots.support, "speedtest")
        makeFile(roots.data, "kill-process.json")
        makeFile(roots.data, "speedtest.json")
        makeDirectory(roots.temp, "\(RaycastExtensionCleanup.workspacePrefix)STRAY")

        let report = RaycastExtensionCleanup.clean(installed: ["kill-process"], in: roots)

        expect(exists(roots.support, "kill-process"), "an installed extension keeps its scratch dir")
        expect(exists(roots.data, "kill-process.json"), "an installed extension keeps its data")
        expect(!exists(roots.support, "speedtest"), "an orphaned scratch dir goes")
        expect(!exists(roots.data, "speedtest.json"), "an orphaned data file goes")
        expect(!exists(roots.temp, "\(RaycastExtensionCleanup.workspacePrefix)STRAY"), "a stray workspace goes")
        expect(report.items == 3, "the report counts every removal: \(report.items)")
        expect(report.bytes > 0, "the report measures what it freed: \(report.bytes)")
    }

    /// An npm-scoped name flattens the same way everywhere, or its files orphan themselves.
    @Test static func scopedNamesMatchTheirDirectories() {
        let (roots, base) = makeRoots()
        defer { try? FileManager.default.removeItem(at: base) }

        makeDirectory(roots.support, RaycastExtensionCatalog.safeName("@scope/thing"))
        makeFile(roots.data, "\(RaycastExtensionCatalog.safeName("@scope/thing")).json")

        let report = RaycastExtensionCleanup.clean(installed: ["@scope/thing"], in: roots)

        expect(report.isEmpty, "a scoped name matches its own directory: \(report.items) removed")
        expect(exists(roots.support, "scope-thing"), "the scoped scratch dir survives")
    }

    @Test static func reclaimableMatchesClean() {
        let (roots, base) = makeRoots()
        defer { try? FileManager.default.removeItem(at: base) }

        makeDirectory(roots.support, "gone-one")
        makeDirectory(roots.support, "gone-two")
        makeFile(roots.data, "gone-one.json")

        let predicted = RaycastExtensionCleanup.reclaimable(installed: [], in: roots)
        let actual = RaycastExtensionCleanup.clean(installed: [], in: roots)

        expect(predicted.items == 3, "reclaimable counts every stray: \(predicted.items)")
        expect(predicted == actual, "reclaimable predicts clean exactly")
    }

    /// Nothing to do is not a failure, and neither is a root that was never created.
    @Test static func emptyAndMissingRootsAreSafe() {
        let (roots, base) = makeRoots()
        defer { try? FileManager.default.removeItem(at: base) }

        expect(RaycastExtensionCleanup.clean(installed: [], in: roots).isEmpty, "empty roots report nothing")

        let missing = RaycastExtensionCleanup.Roots(
            temp: base.appendingPathComponent("nope-temp"),
            support: base.appendingPathComponent("nope-support"),
            data: base.appendingPathComponent("nope-data"))
        expect(RaycastExtensionCleanup.clean(installed: [], in: missing).isEmpty, "missing roots report nothing")
        RaycastExtensionCleanup.sweepWorkspaces(in: missing.temp)
    }

    /// Settings cleans up while the main app may be building, so only a dead process's work is stale.
    @Test static func aRunningBuildIsNotAStray() {
        let (roots, base) = makeRoots()
        defer { try? FileManager.default.removeItem(at: base) }

        let workspace = RaycastExtensionCleanup.workspace(in: roots.temp)
        try? FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        RaycastExtensionCleanup.sweepWorkspaces(in: roots.temp)
        let report = RaycastExtensionCleanup.clean(installed: [], in: roots)
        expect(report.isEmpty, "a build in progress is not offered for clean-up")
        expect(FileManager.default.fileExists(atPath: workspace.path), "a build in progress is kept")

        // No process ever has this ID, so it stands for one that crashed.
        let own = "\(ProcessInfo.processInfo.processIdentifier)-"
        let name = workspace.lastPathComponent.replacingOccurrences(of: own, with: "99999999-")
        makeDirectory(roots.temp, name)
        RaycastExtensionCleanup.sweepWorkspaces(in: roots.temp)
        expect(!exists(roots.temp, name), "what a crashed build left is swept")
    }

    @Test static func executableAssetsAreRestored() {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ext-mode-test-\(UUID().uuidString)", isDirectory: true)
        let assets = base.appendingPathComponent("assets", isDirectory: true)
        try? FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let binary = assets.appendingPathComponent("helper")
        let script = assets.appendingPathComponent("script")
        let text = assets.appendingPathComponent("readme")
        try? Data([0xCF, 0xFA, 0xED, 0xFE]).write(to: binary)
        try? Data("#!/bin/sh\nexit 0\n".utf8).write(to: script)
        try? Data("ordinary asset".utf8).write(to: text)
        for file in [binary, script, text] {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o644], ofItemAtPath: file.path)
        }

        try? RaycastExtensionCatalog.restoreExecutablePermissions(in: base)

        expect(FileManager.default.isExecutableFile(atPath: binary.path), "a Mach-O helper is repaired")
        expect(FileManager.default.isExecutableFile(atPath: script.path), "a script helper is repaired")
        expect(!FileManager.default.isExecutableFile(atPath: text.path), "an ordinary asset stays data")
    }

    /// Raycast Beta keeps extensions under `raycast-x`; checking only `raycast` missed it.
    @Test static func bothRaycastChannelsAreSearched() {
        let roots = RaycastExtensionCatalog.raycastExtensionRoots().map(\.path)
        expect(roots.count == 2, "both channels are searched: \(roots.count)")
        expect(
            roots.contains { $0.hasSuffix("/.config/raycast/extensions") },
            "the stable channel is searched")
        expect(
            roots.contains { $0.hasSuffix("/.config/raycast-x/extensions") },
            "the beta channel is searched")
    }

    @Test static func bundledDependenciesSurviveInstall() {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ext-install-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source", isDirectory: true)
        let dependencies = source.appendingPathComponent("node_modules/example", isDirectory: true)
        let destination = base.appendingPathComponent("installed", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dependencies, withIntermediateDirectories: true)
            let manifest =
                #"{"name":"fixture","title":"Fixture","commands":[{"name":"main","title":"Main","mode":"no-view"}]}"#
            try Data(manifest.utf8).write(to: source.appendingPathComponent("package.json"))
            try Data("module.exports = {};".utf8).write(to: source.appendingPathComponent("main.js"))
            try Data("source map".utf8).write(to: source.appendingPathComponent("main.js.map"))
            try Data("module.exports = 42;".utf8).write(to: dependencies.appendingPathComponent("index.js"))
            let installed = try RaycastExtensionCatalog.install(from: source, in: destination, excluding: .none)
            let copied = installed.directory.appendingPathComponent("node_modules/example/index.js")
            let content = try String(contentsOf: copied, encoding: .utf8)
            expect(content == "module.exports = 42;", "bundled dependency bytes survive installation")
            expect(
                !FileManager.default.fileExists(
                    atPath: installed.directory.appendingPathComponent("main.js.map").path),
                "command source maps remain excluded")
            try FileManager.default.removeItem(at: source.appendingPathComponent("node_modules"))
            let replaced = try RaycastExtensionCatalog.install(from: source, in: destination, excluding: .none)
            expect(
                !FileManager.default.fileExists(
                    atPath: replaced.directory.appendingPathComponent("node_modules").path),
                "reinstall without dependencies removes the previous bundled packages")
            expect(
                replaced.bundleURL(for: replaced.manifest.commands[0]) != nil, "inlined builds still install")
        } catch {
            expect(false, "install fixture failed: \(error)")
        }
    }
}
