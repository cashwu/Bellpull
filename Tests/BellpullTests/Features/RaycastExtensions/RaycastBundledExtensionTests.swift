import Foundation
import Testing

@testable import Bellpull

/// Every extension this app ships installs, and each command's module loads. Nothing here runs a
/// command: some act the moment they start, like Safari's Close Other Tabs.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct RaycastBundledExtensionTests {
    private let scratch: ScratchDirectory
    private let fm = FileManager.default

    init() throws {
        scratch = try ScratchDirectory("raycast-bundled")
    }

    @Test("E17: every extension the app ships installs, and all of its commands load")
    func shippedExtensionsLoad() async throws {
        let root = try #require(Bundle.bellpull.url(forResource: "RaycastExtensions", withExtension: nil))
        let folders = try fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ).filter { try $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true }
        #expect(!folders.isEmpty)
        for folder in folders {
            if ["sips", "safari", "speedtest", "uuid-generator"].contains(folder.lastPathComponent) {
                let manifest = try RaycastExtensionManifest.load(directory: folder)
                if folder.lastPathComponent == "sips" {
                    #expect(RaycastBundledExtensions.nativeNames.contains("sips"))
                    #expect(manifest.commands.map(\.name) == [
                        "flip-horizontally", "flip-vertically", "rotate", "convert", "resize", "scale",
                        "pad", "apply-filter", "optimize", "create-image", "strip-exif", "remove-bg", "remove-alpha"
                    ])
                } else if folder.lastPathComponent == "safari" {
                    #expect(manifest.commands.count == 16)
                } else if folder.lastPathComponent == "speedtest" {
                    #expect(manifest.commands.map(\.name) == ["index", "history"])
                    #expect(!fm.fileExists(atPath: folder.appending(path: "node_modules").path))
                } else {
                    #expect(manifest.commands.count == 9)
                    #expect(fm.isExecutableFile(atPath: HelperExecutable.uuidGenerator.path))
                }
                for command in manifest.commands {
                    #expect(!fm.fileExists(atPath: folder.appending(path: "\(command.name).js").path))
                }
                continue
            }
            let problems = try await problems(in: folder)
            #expect(problems.isEmpty, "\(folder.lastPathComponent): \(problems.joined(separator: "\n"))")
        }
    }

    @Test("E18: a command that requires a missing module is named, and the others are not")
    func missingModule() async throws {
        let folder = try write([
            "fine": "module.exports.default = async () => {};",
            "broken": #"require("not-shipped"); module.exports.default = async () => {};"#
        ])
        let problems = try await problems(in: folder)
        #expect(problems.count == 1)
        #expect(problems.first?.hasPrefix("broken: ") == true)
        #expect(problems.first?.contains("not-shipped") == true)
    }

    @Test("A command without its .js is named")
    func missingFile() async throws {
        let folder = try write(["fine": "module.exports.default = async () => {};", "absent": nil])
        #expect(try await problems(in: folder) == ["absent: no .js"])
    }

    @Test("A command that exports nothing to run is named")
    func missingExport() async throws {
        let folder = try write(["empty": "module.exports.other = 1;"])
        #expect(try await problems(in: folder).first?.hasPrefix("empty: ") == true)
    }

    @Test("A folder that a deploy would put somewhere else than an install is named")
    func folderName() async throws {
        let folder = try write(["fine": "module.exports.default = async () => {};"], name: "@scope/fixture")
        #expect(try await problems(in: folder) == ["the folder should be named @scope-fixture"])
    }

    @Test("The check loads a command without running it")
    func neverRuns() async throws {
        let marker = scratch.url.appending(path: "ran")
        let folder = try write([
            "eager": """
            const fs = require("fs");
            module.exports.default = async () => { fs.writeFileSync("\(marker.path)", "ran"); };
            """
        ])
        #expect(try await problems(in: folder).isEmpty)
        #expect(!fm.fileExists(atPath: marker.path))
    }

    @Test("A command that reads its preferences while loading gets the manifest's defaults")
    func preferenceDefaults() async throws {
        let code = """
            const { getPreferenceValues } = require("@raycast/api");
            getPreferenceValues().browser.toLowerCase();
            module.exports.default = async () => {};
            """
        let folder = try write(
            ["reader": code], preferences: [["name": "browser", "type": "textfield", "default": "Safari"]])
        #expect(try await problems(in: folder).isEmpty)
    }

    // MARK: - The check

    /// What keeps an extension from shipping, one line per command.
    private func problems(in folder: URL) async throws -> [String] {
        // Read from the file: the parser drops a command it cannot use without saying so.
        let json = try JSONSerialization.jsonObject(
            with: Data(contentsOf: folder.appending(path: "package.json")))
        let declared = ((json as? [String: Any])?["commands"] as? [[String: Any]] ?? [])
            .map { $0["name"] as? String ?? "?" }
        var problems: [String] = []
        let library = scratch.url.appending(path: "Library", directoryHint: .isDirectory)
        let owner = try RaycastExtensionCatalog.install(from: folder, in: library, excluding: .none)
        // A deploy copies the folder under its own name, so it must be the one an install would use.
        if folder.lastPathComponent != owner.directory.lastPathComponent {
            problems.append("the folder should be named \(owner.directory.lastPathComponent)")
        }
        for name in declared {
            guard let command = owner.command(named: name) else {
                problems.append("\(name): not a command Bellpull can list")
                continue
            }
            guard let file = owner.bundleURL(for: command) else {
                problems.append("\(name): no .js")
                continue
            }
            if let reason = try await loadFailure(of: command, at: file, in: owner) {
                problems.append("\(name): \(reason)")
            }
        }
        return problems
    }

    /// Swaps the export for an empty command once the module has loaded, so only that part is real.
    private func loadFailure(
        of command: RaycastExtensionCommand, at file: URL, in owner: InstalledRaycastExtension
    ) async throws -> String? {
        let code =
            try String(contentsOf: file, encoding: .utf8) + """

                ;if (typeof (module.exports?.default ?? module.exports) !== "function") {
                  throw new Error("exports no command");
                }
                module.exports = { default: async () => {} };
                """
        var preferences: [String: RaycastExtensionPreferenceValue] = [:]
        for schema in owner.manifest.preferences + command.preferences {
            preferences[schema.name] = schema.runtimeValue(nil)
        }
        // Loading is still third-party code: it gets a home of its own, not the user's.
        let home = scratch.url.appending(path: "home", directoryHint: .isDirectory)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        var config = RaycastExtensionBootConfig.current(supportDirectory: home)
        config.homeDirectory = home.path
        config.environmentVariables["HOME"] = home.path
        var context = RaycastExtensionTests.launchContext(
            extensionName: owner.manifest.name, command: command.name, mode: .noView,
            assets: owner.assetsPath, preferences: preferences)
        context.supportPath = home.path

        let (runtime, host, recorder) = RaycastExtensionTests.makeRuntime()
        defer { withExtendedLifetime(host) { runtime.shutdown() } }
        try await runtime.boot(config: config)
        await runtime.start(session: "load", code: code, file: file, mode: .noView, context: context)
        await RaycastExtensionTests.settle { recorder.finished || !recorder.failures.isEmpty }
        // A promise the module started may still reject after the empty command has finished.
        await RaycastExtensionTests.settle(20)
        await runtime.stop(session: "load")
        if let failure = recorder.failures.first { return failure }
        return recorder.finished ? nil : "did not finish loading"
    }

    // MARK: - Fixtures

    /// A nil body leaves the command declared but not built.
    private func write(
        _ commands: [String: String?], name: String = "fixture", preferences: [[String: Any]] = []
    ) throws -> URL {
        let folder = scratch.url.appending(path: "fixture", directoryHint: .isDirectory)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "name": name, "title": "Fixture", "preferences": preferences,
            "commands": commands.keys.sorted().map { ["name": $0, "title": $0, "mode": "no-view"] }
        ]
        try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appending(path: "package.json"))
        for case (let name, let code?) in commands {
            try Data(code.utf8).write(to: folder.appending(path: "\(name).js"))
        }
        return folder
    }
}
