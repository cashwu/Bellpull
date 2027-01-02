import CryptoKit
import Foundation

/// The extensions this app ships, and what it takes for the install folder to match them.
struct RaycastBundledExtensions: Sendable {
    struct DeployResult: Sendable, Equatable {
        /// What a deploy took away, for whoever keyed something to it.
        struct Retired: Sendable, Equatable {
            var entryIDs: [String] = []
            var extensionNames: [String] = []
        }

        /// Names whose files were replaced this time.
        var deployed: [String] = []
        var retired = Retired()
        /// Titles that could not be brought up to date.
        var failed: [String] = []
    }

    static let app = Self(root: Bundle.main.resourceURL?.appendingPathComponent("RaycastExtensions"))
    static let none = Self(root: nil)

    /// Travels inside the folder it describes: an older Bellpull that reinstalls over it drops it too.
    private static let versionFile = ".tinycast-bundled"

    /// By name key. Nil when the app has no such folder, which must not read as "ships none".
    private let sources: [String: URL]?

    init(root: URL?) {
        sources = root.flatMap(Self.folders).map { folders in
            Dictionary(
                folders.map { (RaycastExtensionCatalog.nameKey($0.lastPathComponent), $0) },
                uniquingKeysWith: { first, _ in first })
        }
    }

    static let nativeNames: Set<String> = ["uuid-generator", "speedtest", "safari", "sips"]

    var uuidGenerator: InstalledRaycastExtension? { native("uuid-generator") }
    var imageModification: InstalledRaycastExtension? { native("sips") }
    var safari: InstalledRaycastExtension? { native("safari") }
    var speedtest: InstalledRaycastExtension? { native("speedtest") }

    private func native(_ name: String) -> InstalledRaycastExtension? {
        guard let directory = sources?[name],
            let manifest = try? RaycastExtensionManifest.load(directory: directory),
            manifest.name == name else { return nil }
        return InstalledRaycastExtension(manifest: manifest, directory: directory)
    }

    /// True for every name that would share a shipped extension's stored data.
    func contains(_ name: String) -> Bool {
        sources?[RaycastExtensionCatalog.nameKey(name)] != nil
    }

    /// Copies out what changed: an extension may rewrite its own files, which would break the app's
    /// signature. One that fails keeps what was installed and never stops the others.
    func deploy(into directory: URL) -> DeployResult {
        var result = DeployResult()
        guard let sources else { return result }
        for (key, source) in sources.sorted(by: { $0.key < $1.key }) {
            let manifest = try? RaycastExtensionManifest.load(directory: source)
            do {
                guard let manifest else { throw RaycastExtensionCatalog.InstallError.notAnExtension(source) }
                let destination = directory.appendingPathComponent(source.lastPathComponent, isDirectory: true)
                try deploy(manifest, from: source, to: destination, result: &result)
                try removeCopies(of: manifest, key: key, besides: destination, in: directory, result: &result)
            } catch {
                result.failed.append(manifest?.title ?? source.lastPathComponent)
            }
        }
        for folder in Self.folders(in: directory) ?? [] {
            guard Self.deployedVersion(in: folder) != nil else { continue }
            let name = Self.name(of: folder)
            guard !contains(name) else { continue }
            let manifest = try? RaycastExtensionManifest.load(directory: folder)
            do {
                try Self.remove(folder)
                result.retired.add(manifest, replacedBy: nil)
            } catch {
                result.failed.append(manifest?.title ?? name)
            }
        }
        return result
    }

    private func deploy(
        _ manifest: RaycastExtensionManifest, from source: URL, to destination: URL, result: inout DeployResult
    ) throws {
        let version = try Self.contentVersion(of: source)
        guard !Self.isIntact(destination, version: version, manifest: manifest) else { return }
        let previous = try? RaycastExtensionManifest.load(directory: destination)

        let staged = RaycastExtensionCleanup.workspace(in: FileManager.default.temporaryDirectory)
        defer { try? FileManager.default.removeItem(at: staged) }
        try FileManager.default.copyItem(at: source, to: staged)
        try Data(version.utf8).write(to: staged.appendingPathComponent(Self.versionFile))
        try RaycastExtensionCatalog.swapIn(staged, at: destination)

        result.deployed.append(manifest.name)
        result.retired.add(previous, replacedBy: manifest)
    }

    /// `@hello` beside `hello` would share its stored data. On a disk that ignores case, `Hello` is
    /// the folder just deployed.
    private func removeCopies(
        of manifest: RaycastExtensionManifest, key: String, besides destination: URL, in directory: URL,
        result: inout DeployResult
    ) throws {
        let deployed = Self.fileNumber(of: destination)
        for folder in Self.folders(in: directory) ?? []
        where RaycastExtensionCatalog.nameKey(Self.name(of: folder)) == key && Self.fileNumber(of: folder) != deployed {
            let copy = try? RaycastExtensionManifest.load(directory: folder)
            try Self.remove(folder)
            result.retired.add(copy, replacedBy: manifest)
        }
    }

    // MARK: - The install folder

    /// Its own rewrites do not count as damage; only what the launcher needs to run it does.
    private static func isIntact(_ folder: URL, version: String, manifest: RaycastExtensionManifest) -> Bool {
        guard deployedVersion(in: folder) == version else { return false }
        let files = ["package.json"] + (nativeNames.contains(manifest.name) ? [] : manifest.commands.map { "\($0.name).js" })
        return files.allSatisfy {
            FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
        }
    }

    private static func deployedVersion(in folder: URL) -> String? {
        try? String(contentsOf: folder.appendingPathComponent(versionFile), encoding: .utf8)
    }

    private static func name(of folder: URL) -> String {
        (try? RaycastExtensionManifest.load(directory: folder))?.name ?? folder.lastPathComponent
    }

    private static func fileNumber(of folder: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: folder.path))?[.systemFileNumber] as? Int
    }

    /// Nil when it cannot be read, as opposed to empty.
    private static func folders(in directory: URL) -> [URL]? {
        try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
    }

    /// Moved out first, so a delete that stops halfway never leaves half an extension behind.
    private static func remove(_ folder: URL) throws {
        let doomed = RaycastExtensionCleanup.workspace(in: FileManager.default.temporaryDirectory)
        try FileManager.default.moveItem(at: folder, to: doomed)
        try? FileManager.default.removeItem(at: doomed)
    }

    // MARK: - The content version

    /// From the files themselves: rebuilding an edited source moves neither its version nor its commit.
    private static func contentVersion(of source: URL) throws -> String {
        var failure: (any Error)?
        let walker = FileManager.default.enumerator(
            at: source, includingPropertiesForKeys: [.isDirectoryKey], options: [.producesRelativePathURLs],
            errorHandler: { _, error in
                failure = error
                return false
            })
        var files: [URL] = []
        while let file = walker?.nextObject() as? URL {
            guard file.lastPathComponent != ".DS_Store",
                try file.resourceValues(forKeys: [.isDirectoryKey]).isDirectory != true
            else { continue }
            files.append(file)
        }
        if let failure { throw failure }

        var hash = SHA256()
        for file in files.sorted(by: { $0.relativePath < $1.relativePath }) {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            let isLink = attributes[.type] as? FileAttributeType == .typeSymbolicLink
            let content =
                isLink
                ? Data(try FileManager.default.destinationOfSymbolicLink(atPath: file.path).utf8)
                : try Data(contentsOf: file, options: .mappedIfSafe)
            let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
            let kind = isLink ? "link" : permissions & 0o111 == 0 ? "file" : "executable"
            // The length closes each record, so no two trees can spell the same bytes.
            hash.update(data: Data("\(file.relativePath)\0\(kind)\0\(content.count)\0".utf8))
            hash.update(data: content)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

extension RaycastBundledExtensions.DeployResult.Retired {
    /// Whatever of the old one the new one does not answer to.
    fileprivate mutating func add(_ old: RaycastExtensionManifest?, replacedBy new: RaycastExtensionManifest?) {
        guard let old else { return }
        let kept = Set(new.map(\.commandEntryIDs) ?? [])
        entryIDs += old.commandEntryIDs.filter { !kept.contains($0) }
        if old.name != new?.name { extensionNames.append(old.name) }
    }
}
