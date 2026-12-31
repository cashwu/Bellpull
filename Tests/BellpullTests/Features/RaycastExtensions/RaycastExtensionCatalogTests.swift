import Foundation
import Testing

@testable import Tinycast

@MainActor
struct RaycastExtensionCatalogTests {
    private let scratch: ScratchDirectory
    private var installs: URL { scratch.url.appending(path: "installs", directoryHint: .isDirectory) }

    init() throws { scratch = try ScratchDirectory("raycast-catalog") }

    /// An extension folder as `ray build` leaves it.
    private func makeSource(
        _ folder: String, name: String = "hello", commands: [String] = ["greet"], built: Bool = true,
        body: String = "module.exports.default = () => null;"
    ) throws -> URL {
        let source = scratch.url.appending(path: folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "name": name, "title": "Hello",
            "commands": commands.map { ["name": $0, "title": $0, "mode": "view"] }
        ]
        try JSONSerialization.data(withJSONObject: manifest).write(to: source.appending(path: "package.json"))
        if built {
            for command in commands where !command.contains("/") {
                try Data(body.utf8).write(to: source.appending(path: "\(command).js"))
            }
        }
        return source
    }

    private func installed() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: installs.path)) ?? []).sorted()
    }

    @Test("E9: a folder without built commands installs nothing")
    func unbuiltFolder() throws {
        let source = try makeSource("unbuilt", built: false)
        #expect(throws: RaycastExtensionCatalog.InstallError.self) {
            try RaycastExtensionCatalog.install(from: source, in: installs, excluding: .none)
        }
        #expect(installed().isEmpty)
    }

    @Test("E10: a reinstall that fails keeps the version that worked")
    func failedReinstall() throws {
        let first = try makeSource("first", body: "// one")
        let copy = try RaycastExtensionCatalog.install(from: first, in: installs, excluding: .none)
        let second = try makeSource("second", body: "// two")
        let assets = second.appending(path: "assets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: assets.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: assets.path)
        }

        #expect(throws: RaycastExtensionCatalog.InstallError.self) {
            try RaycastExtensionCatalog.install(from: second, in: installs, excluding: .none)
        }
        let kept = try? String(contentsOf: copy.directory.appending(path: "greet.js"), encoding: .utf8)
        #expect(kept == "// one")
        #expect(installed() == ["hello"], "nothing half-installed is left beside it")
    }

    @Test("a reinstall replaces every file of the old version")
    func reinstallReplaces() throws {
        try RaycastExtensionCatalog.install(
            from: makeSource("first", commands: ["greet", "wave"]), in: installs, excluding: .none)
        let next = try RaycastExtensionCatalog.install(from: makeSource("second"), in: installs, excluding: .none)
        let files = try FileManager.default.contentsOfDirectory(atPath: next.directory.path).sorted()
        #expect(files == ["greet.js", "package.json"])
        #expect(installed() == ["hello"])
    }

    @Test("a manifest cannot name a path outside its own folder", arguments: ["..", ".", "", "../../x", ".hidden"])
    func extensionNameEscapes(name: String) throws {
        let source = try makeSource("evil", name: name)
        #expect(throws: (any Error).self) {
            try RaycastExtensionCatalog.install(from: source, in: installs, excluding: .none)
        }
        #expect(installed().isEmpty)
    }

    @Test("a command that names another folder is not installed")
    func commandNameEscapes() throws {
        let source = try makeSource("evil", commands: ["../outside"])
        try Data("// outside".utf8).write(to: scratch.url.appending(path: "outside.js"))
        #expect(throws: (any Error).self) {
            try RaycastExtensionCatalog.install(from: source, in: installs, excluding: .none)
        }
        #expect(installed().isEmpty)
    }

    @Test(
        "R5: a name that would share another extension's stored data is refused",
        arguments: [("hello", "@hello"), ("me-hello", "me/hello"), ("hello", "Hello")])
    func namesThatShareData(_ first: String, _ second: String) throws {
        try RaycastExtensionCatalog.install(from: makeSource("first", name: first), in: installs, excluding: .none)
        let source = try makeSource("second", name: second)
        #expect(throws: RaycastExtensionCatalog.InstallError.self) {
            try RaycastExtensionCatalog.install(from: source, in: installs, excluding: .none)
        }
        #expect(RaycastExtensionCatalog.scan(in: installs).map(\.manifest.name) == [first])
    }

    @Test("a build that leaves a process holding its output still finishes")
    func lingeringChild() async throws {
        let started = ContinuousClock.now
        let result = try await RaycastExtensionInstaller(directory: installs, excluding: .none).run(
            URL(filePath: "/bin/sh"), arguments: ["-c", "echo built; sleep 8 &"], in: scratch.url)
        #expect(result.status == 0)
        #expect(result.trimmedOutput == "built")
        #expect(ContinuousClock.now - started < .seconds(6))
    }

    @Test("Settings can name an installed command from its entry ID")
    func commandTitle() throws {
        try RaycastExtensionCatalog.install(from: makeSource("scoped", name: "@me/hello"), in: installs, excluding: .none)
        func title(_ entryID: String) throws -> String? {
            let reference = try #require(RaycastExtensionCommandRef(entryID: entryID))
            return RaycastExtensionCatalog.commandTitle(reference, in: installs)
        }
        #expect(try title("raycast-extension:@me/hello/greet") == "greet")
        #expect(try title("raycast-extension:@me/hello/gone") == nil)
        #expect(try title("raycast-extension:../greet") == nil)
    }

    @Test("a scoped name installs into one folder")
    func scopedName() throws {
        let copy = try RaycastExtensionCatalog.install(
            from: makeSource("scoped", name: "@me/hello"), in: installs, excluding: .none)
        #expect(copy.directory.deletingLastPathComponent().path == installs.path)
        #expect(copy.manifest.name == "@me/hello")
    }

    @Test("E25: an import copies what Raycast built and leaves Raycast's files as they were")
    func importFromRaycast() throws {
        let raycast = scratch.url.appending(path: "raycast", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raycast, withIntermediateDirectories: true)
        // Raycast keys its folders by UUID, and a source-only one is not offered.
        for (folder, name, built) in [("4F1C", "hello", true), ("9A2B", "draft", false)] {
            try FileManager.default.moveItem(
                at: makeSource(folder, name: name, built: built), to: raycast.appending(path: folder))
        }
        func snapshot() throws -> [String: Data] {
            let folder = raycast.appending(path: "4F1C")
            return try Dictionary(
                uniqueKeysWithValues: FileManager.default.contentsOfDirectory(atPath: folder.path).map {
                    ($0, try Data(contentsOf: folder.appending(path: $0)))
                })
        }
        let before = try snapshot()

        let offered = RaycastExtensionCatalog.importableFromRaycast(in: [raycast])
        #expect(offered.map(\.manifest.name) == ["hello"])
        for owner in offered { try RaycastExtensionCatalog.install(from: owner.directory, in: installs, excluding: .none) }
        #expect(installed() == ["hello"])
        #expect(try snapshot() == before)
    }

    @Test("E23: a store download that fails installs nothing")
    func offlineStoreInstall() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OfflineFixture.self]
        let installer = RaycastExtensionInstaller(
            directory: installs, excluding: .none,
            client: RaycastExtensionStoreClient(session: URLSession(configuration: configuration)))
        let listing = RaycastExtensionListing(
            id: "1", name: "hello", title: "Hello", summary: "", author: "a", lightIconURL: nil,
            darkIconURL: nil, commandCount: 1, downloadCount: nil,
            downloadURL: try #require(URL(string: "https://offline.test/hello.zip")), commitSHA: nil)
        await #expect(throws: (any Error).self) {
            try await installer.install(listing, onProgress: { _ in })
        }
        #expect(installed().isEmpty)
    }
}

private final class OfflineFixture: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}
