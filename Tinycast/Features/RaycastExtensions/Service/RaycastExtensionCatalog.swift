import Foundation

struct InstalledRaycastExtension: Sendable, Hashable, Identifiable {
    let manifest: RaycastExtensionManifest
    let directory: URL
    /// Read by `scan`, off the main actor, so publishing launcher rows never touches the disk.
    var installedAt: Date?
    /// Moves with every install: the replaced folder keeps its dates, but its files are new.
    var revision = 0

    var id: String { manifest.name }
    var title: String { manifest.title }

    var commandEntryIDs: [String] { manifest.commandEntryIDs }

    /// Assets usually live in `assets/`, but a few manifests point at the extension root.
    var iconPath: String? {
        guard let icon = manifest.icon else { return nil }
        let candidates = [
            directory.appendingPathComponent("assets").appendingPathComponent(icon),
            directory.appendingPathComponent(icon)
        ]
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }?.path
    }

    var assetsPath: String { directory.appendingPathComponent("assets").path }

    func bundleURL(for command: RaycastExtensionCommand) -> URL? {
        let url = directory.appendingPathComponent("\(command.name).js")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func command(named name: String) -> RaycastExtensionCommand? {
        manifest.commands.first { $0.name == name }
    }
}

struct RaycastExtensionCommandRef: Codable, Sendable, Hashable {
    let extensionName: String
    let commandName: String

    /// The `AppEntry.id` an extension command is surfaced under.
    static let entryIDPrefix = "raycast-extension:"

    var entryID: String { "\(Self.entryIDPrefix)\(extensionName)/\(commandName)" }

    init(extensionName: String, commandName: String) {
        self.extensionName = extensionName
        self.commandName = commandName
    }

    init?(entryID: String) {
        guard entryID.hasPrefix(Self.entryIDPrefix) else { return nil }
        let body = entryID.dropFirst(Self.entryIDPrefix.count)
        guard let slash = body.lastIndex(of: "/") else { return nil }
        extensionName = String(body[body.startIndex..<slash])
        commandName = String(body[body.index(after: slash)...])
    }
}

/// Where this Mac keeps Raycast extensions and everything they stored; never the native ones' places.
struct RaycastExtensionLocations: Sendable {
    let root: URL

    /// Keyed by bundle id, so a Debug build never shares installs with a release channel.
    static let standard: RaycastExtensionLocations = {
        let base =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? FileManager.default.homeDirectoryForCurrentUser
        let bundleID = Bundle.main.bundleIdentifier ?? "com.abueammar.tinycast"
        return RaycastExtensionLocations(
            root: base.appendingPathComponent(bundleID, isDirectory: true))
    }()

    var extensions: URL { root.appendingPathComponent("raycast-extensions", isDirectory: true) }

    var storage: URL { root.appendingPathComponent("raycast-extension-data", isDirectory: true) }

    /// Outside `storage`, whose every file the cleanup sweep reads as one extension's own.
    var commandMetadata: URL {
        root.appendingPathComponent("raycast-extension-commands.json", isDirectory: false)
    }

    /// Outside the directories the cleanup sweep reads, like `commandMetadata`.
    var storeVersions: URL {
        root.appendingPathComponent("raycast-extension-versions.json", isDirectory: false)
    }

    var support: URL { root.appendingPathComponent("raycast-extension-support", isDirectory: true) }

    /// Per-extension `environment.supportPath` — an extension's own scratch directory.
    func support(for name: String) -> URL {
        support.appendingPathComponent(RaycastExtensionCatalog.safeName(name), isDirectory: true)
    }
}

/// Finds and installs extensions, stored in Raycast's own layout so a built one imports as-is.
enum RaycastExtensionCatalog {
    /// npm-style names flattened to one path segment; a second copy that drifts orphans every file.
    static func safeName(_ name: String) -> String {
        name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: "@", with: "")
    }

    /// What two names share when they would share stored data, on a disk that ignores case.
    static func nameKey(_ name: String) -> String {
        safeName(name).lowercased()
    }

    /// A manifest is third-party text that becomes a path, so a name may never climb out of its folder.
    static func isSafeName(_ name: String) -> Bool {
        let flattened = safeName(name)
        return !flattened.isEmpty && !flattened.hasPrefix(".") && !name.hasPrefix(".")
    }

    /// A command's file sits beside the manifest, never in a folder below or above it.
    static func isSafeCommandName(_ name: String) -> Bool {
        isSafeName(name) && !name.contains("/")
    }

    /// `raycast-x` is Beta v2; both roots can exist, and switching leaves the other one empty.
    static func raycastExtensionRoots() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["raycast", "raycast-x"].map {
            home.appendingPathComponent(".config/\($0)/extensions", isDirectory: true)
        }
    }

    /// The first root holding anything, so an empty channel never reads as not installed.
    static func raycastExtensionsDirectory() -> URL? {
        raycastExtensionRoots().first { root in
            let entries = try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            return !(entries ?? []).isEmpty
        }
    }

    /// An unreadable or half-written directory is skipped rather than failing the whole scan.
    nonisolated static func scan(in root: URL) -> [InstalledRaycastExtension] {
        let entries =
            (try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: [.isDirectoryKey, .addedToDirectoryDateKey],
                options: [.skipsHiddenFiles])) ?? []
        return
            entries
            .compactMap { directory -> InstalledRaycastExtension? in
                try? restoreExecutablePermissions(in: directory)
                guard let manifest = try? RaycastExtensionManifest.load(directory: directory),
                    manifest.supportsMacOS
                else { return nil }
                let added = try? directory.resourceValues(forKeys: [.addedToDirectoryDateKey])
                let file = directory.appendingPathComponent("package.json").path
                let attributes = try? FileManager.default.attributesOfItem(atPath: file)
                return InstalledRaycastExtension(
                    manifest: manifest, directory: directory, installedAt: added?.addedToDirectoryDate,
                    revision: (attributes?[.systemFileNumber] as? Int) ?? 0)
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// GitHub's raw-file downloads lose mode bits, so restore runnable helper assets by content.
    nonisolated static func restoreExecutablePermissions(in directory: URL) throws {
        let fileManager = FileManager.default
        let assets = directory.appendingPathComponent("assets", isDirectory: true)
        guard
            let enumerator = fileManager.enumerator(
                at: assets,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles])
        else { return }

        while let file = enumerator.nextObject() as? URL {
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                !fileManager.isExecutableFile(atPath: file.path), isExecutablePayload(file)
            else { continue }
            let attributes = try fileManager.attributesOfItem(atPath: file.path)
            let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0o644
            let executeBits = (permissions & 0o444) >> 2
            try fileManager.setAttributes(
                [.posixPermissions: permissions | executeBits], ofItemAtPath: file.path)
        }
    }

    private nonisolated static func isExecutablePayload(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4) else { return false }
        let bytes = Array(data)
        if bytes.starts(with: [0x23, 0x21]) { return true }
        return [
            [0xCA, 0xFE, 0xBA, 0xBE], [0xBE, 0xBA, 0xFE, 0xCA],
            [0xCA, 0xFE, 0xBA, 0xBF], [0xBF, 0xBA, 0xFE, 0xCA],
            [0xCE, 0xFA, 0xED, 0xFE], [0xCF, 0xFA, 0xED, 0xFE],
            [0xFE, 0xED, 0xFA, 0xCE], [0xFE, 0xED, 0xFA, 0xCF]
        ].contains(bytes)
    }

    // MARK: - Install

    enum InstallError: LocalizedError {
        case notAnExtension(URL)
        case noBuiltCommands(String)
        case wrongPlatform(String)
        case nameTaken(String)
        case builtIn(String)
        case copyFailed(String)

        var errorDescription: String? {
            switch self {
            case .notAnExtension(let url):
                return String(
                    localized: """
                        \(url.lastPathComponent) doesn't contain a Raycast extension (no package.json \
                        with commands).
                        """)
            case .noBuiltCommands(let name):
                return String(
                    localized: """
                        \(name) has no built command bundles. Tinycast installs prebuilt extensions — run \
                        `ray build` in the extension folder first, or import one from an installed Raycast.
                        """)
            case .wrongPlatform(let name):
                return String(localized: "\(name) doesn't support macOS.")
            case .nameTaken(let name):
                return String(localized: "Its name is too close to \(name), which is already installed.")
            case .builtIn(let name):
                return String(localized: "\(name) is built into Tinycast, so no other copy can be installed.")
            case .copyFailed(let reason):
                return String(localized: "Couldn't install the extension: \(reason)")
            }
        }
    }

    static func commandTitle(_ reference: RaycastExtensionCommandRef, in directory: URL) -> String? {
        guard isSafeName(reference.extensionName) else { return nil }
        let folder = folder(for: reference.extensionName, in: directory)
        return (try? RaycastExtensionManifest.load(directory: folder))?
            .commands.first { $0.name == reference.commandName }?.title
    }

    private static func folder(for name: String, in directory: URL) -> URL {
        directory.appendingPathComponent(
            name.replacingOccurrences(of: "/", with: "-"), isDirectory: true)
    }

    /// Manifest, built commands, `assets/` and any bundled `node_modules` — never `.js.map`s.
    @discardableResult
    static func install(
        from source: URL, in directory: URL, excluding bundled: RaycastBundledExtensions
    ) throws -> InstalledRaycastExtension {
        guard let manifest = try? RaycastExtensionManifest.load(directory: source) else {
            throw InstallError.notAnExtension(source)
        }
        guard !bundled.contains(manifest.name) else { throw InstallError.builtIn(manifest.title) }
        guard manifest.supportsMacOS else { throw InstallError.wrongPlatform(manifest.title) }

        let fm = FileManager.default
        let built = manifest.commands.filter {
            fm.fileExists(atPath: source.appendingPathComponent("\($0.name).js").path)
        }
        guard !built.isEmpty else { throw InstallError.noBuiltCommands(manifest.title) }

        let key = nameKey(manifest.name)
        if let other = scan(in: directory).first(where: {
            $0.manifest.name != manifest.name && nameKey($0.manifest.name) == key
        }) {
            throw InstallError.nameTaken(other.manifest.name)
        }

        let destination = folder(for: manifest.name, in: directory)
        // Built up elsewhere and swapped in whole, so a failed copy leaves the working version alone.
        let staged = RaycastExtensionCleanup.workspace(in: fm.temporaryDirectory)
        defer { try? fm.removeItem(at: staged) }
        do {
            try fm.createDirectory(at: staged, withIntermediateDirectories: true)
            try fm.copyItem(
                at: source.appendingPathComponent("package.json"),
                to: staged.appendingPathComponent("package.json"))
            for command in built {
                let file = "\(command.name).js"
                try fm.copyItem(
                    at: source.appendingPathComponent(file),
                    to: staged.appendingPathComponent(file))
            }
            let assets = source.appendingPathComponent("assets")
            if fm.fileExists(atPath: assets.path) {
                try fm.copyItem(at: assets, to: staged.appendingPathComponent("assets"))
            }
            let nodeModules = source.appendingPathComponent("node_modules")
            if fm.fileExists(atPath: nodeModules.path) {
                try fm.copyItem(
                    at: nodeModules, to: staged.appendingPathComponent("node_modules"))
            }
            try restoreExecutablePermissions(in: staged)
            try swapIn(staged, at: destination)
        } catch {
            throw InstallError.copyFailed(error.localizedDescription)
        }

        // Re-read from the install location so the returned value points at the copy.
        let installedManifest = try RaycastExtensionManifest.load(directory: destination)
        return InstalledRaycastExtension(manifest: installedManifest, directory: destination)
    }

    /// Whole or not at all, so what was installed keeps working until the new folder is in place.
    static func swapIn(_ staged: URL, at destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: staged)
        } else {
            try fm.moveItem(at: staged, to: destination)
        }
    }

    /// Both paths it owns: nothing else collects the scratch dir, and the dialog promises it goes.
    static func uninstall(_ installed: InstalledRaycastExtension, in locations: RaycastExtensionLocations) throws {
        try? FileManager.default.removeItem(at: locations.support(for: installed.manifest.name))
        try FileManager.default.removeItem(at: installed.directory)
    }

    /// Raycast keys installs by UUID, so only the manifest says what a directory holds.
    nonisolated static func importableFromRaycast(
        in roots: [URL] = RaycastExtensionCatalog.raycastExtensionRoots()
    ) -> [InstalledRaycastExtension] {
        let fm = FileManager.default
        let entries = roots.flatMap { root in
            (try? fm.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        }
        return
            entries
            .compactMap { directory -> InstalledRaycastExtension? in
                guard let manifest = try? RaycastExtensionManifest.load(directory: directory),
                    manifest.supportsMacOS,
                    // Skip half-installed or source-only directories.
                    manifest.commands.contains(where: {
                        fm.fileExists(atPath: directory.appendingPathComponent("\($0.name).js").path)
                    })
                else { return nil }
                return InstalledRaycastExtension(manifest: manifest, directory: directory)
            }
            // Both channels can hold one extension; the earlier root wins, so it is offered once.
            .reduce(into: [InstalledRaycastExtension]()) { unique, candidate in
                guard !unique.contains(where: { $0.manifest.name == candidate.manifest.name }) else {
                    return
                }
                unique.append(candidate)
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
}
