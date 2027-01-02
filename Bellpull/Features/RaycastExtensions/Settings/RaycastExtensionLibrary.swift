import Foundation

/// An extension change Settings awaits: the main app makes every one, since it runs them.
enum RaycastExtensionCall: Codable, Sendable {
    case refresh
    case checkForUpdates
    case installFolder(URL)
    case importFromRaycast([URL])
    case update([String])
    case installListing(RaycastExtensionListing)
    case installGitHub(RaycastExtensionGitHubSource)
    case uninstall(String)
}

enum RaycastExtensionCallEvent: Codable, Sendable {
    case installing(RaycastExtensionInstaller.Progress)
    case imported(Int)
}

struct RaycastExtensionCallResult: Codable, Sendable {
    /// Titles a batch could not import or update.
    var failures: [String] = []
    var installedTitle: String?
}

/// Settings' extensions: the catalog from disk, the main app's state, and every change asked of it.
@MainActor
@Observable
final class RaycastExtensionLibrary {
    private(set) var installed: [InstalledRaycastExtension] = []
    /// Set in this window; the main app stores them, since this process never writes storage.
    private var editedPreferences: [String: RaycastExtensionPreferenceValue?] = [:]

    @ObservationIgnored private let mainApp: MainAppLink
    @ObservationIgnored private let bundled = RaycastBundledExtensions.app
    /// Read once per extension, so an uninstall starts it over.
    @ObservationIgnored private var storage = RaycastExtensionStorage(
        directory: RaycastExtensionLocations.standard.storage)

    init(mainApp: MainAppLink) {
        self.mainApp = mainApp
    }

    private var mirrored: MainAppStatus.RaycastExtensions { mainApp.status.raycastExtensions }
    var updates: [String: String] { mirrored.updates }
    var updating: Set<String> { mirrored.updating }
    var catalogRevision: Int { mirrored.catalogRevision }

    /// Ships with the app, so it can be neither removed nor replaced.
    func isBuiltIn(_ name: String) -> Bool { bundled.contains(name) }

    func rescan() async {
        installed = await Task.detached(priority: .utility) {
            RaycastExtensionCatalog.scan(in: RaycastExtensionLocations.standard.extensions).filter { !RaycastBundledExtensions.nativeNames.contains(RaycastExtensionCatalog.nameKey($0.id)) }
        }.value
    }

    /// Read from the disk, as any pane can name a command before this one has scanned.
    func commandTitle(forEntryID entryID: String) -> String? {
        guard let reference = RaycastExtensionCommandRef(entryID: entryID) else { return nil }
        if reference.extensionName == "sips" {
            return bundled.imageModification?.command(named: reference.commandName)?.displayTitle(owner: "sips")
        }
        if reference.extensionName == "safari" {
            return bundled.safari?.command(named: reference.commandName)?.displayTitle(owner: "safari")
        }
        if reference.extensionName == "speedtest" {
            return bundled.speedtest?.command(named: reference.commandName)?.speedtestTitle
        }
        if reference.extensionName == "uuid-generator" {
            return bundled.uuidGenerator?.command(named: reference.commandName)?.uuidTitle
        }
        return RaycastExtensionCatalog.commandTitle(reference, in: RaycastExtensionLocations.standard.extensions)
    }

    /// The disk first, so the rows are there while the main app is still answering.
    func refresh() async {
        await rescan()
        _ = try? await mainApp.callRaycastExtensions(.refresh)
        await rescan()
    }

    func checkForUpdates() async {
        _ = try? await mainApp.callRaycastExtensions(.checkForUpdates)
    }

    func install(from source: URL) async throws {
        try await changeCatalog(.installFolder(source))
    }

    func install(
        _ listing: RaycastExtensionListing, onProgress: @escaping (RaycastExtensionInstaller.Progress) -> Void
    ) async throws {
        try await changeCatalog(.installListing(listing), onProgress: onProgress)
    }

    /// Returns the installed title, for the panel to announce.
    func install(
        _ source: RaycastExtensionGitHubSource, onProgress: @escaping (RaycastExtensionInstaller.Progress) -> Void
    ) async throws -> String {
        try await changeCatalog(.installGitHub(source), onProgress: onProgress).installedTitle ?? ""
    }

    func importAllFromRaycast(
        _ candidates: [InstalledRaycastExtension], onProgress: @escaping (Int) -> Void
    ) async throws -> [String] {
        let result = try await mainApp.callRaycastExtensions(
            .importFromRaycast(candidates.map(\.directory))
        ) { event in
            if case .imported(let done) = event { onProgress(done) }
        }
        await rescan()
        return result.failures
    }

    func update(_ names: [String]) async throws -> [String] {
        let result = try await mainApp.callRaycastExtensions(.update(names))
        await rescan()
        return result.failures
    }

    func uninstall(_ owner: InstalledRaycastExtension) async throws {
        let name = owner.manifest.name
        _ = try await mainApp.callRaycastExtensions(.uninstall(name))
        // Its answers went with it, and a reinstall must not open on them.
        editedPreferences = editedPreferences.filter { !$0.key.hasPrefix(name + "/") }
        storage = RaycastExtensionStorage(directory: RaycastExtensionLocations.standard.storage)
        await rescan()
    }

    /// Scanned off-main: it reads a manifest per directory, and a full Raycast install is dozens.
    func raycastImportCandidates() async -> [RaycastImportCandidate] {
        let candidates = await Task.detached(priority: .userInitiated) {
            RaycastExtensionCatalog.importableFromRaycast()
        }.value
        return Self.importCandidates(
            from: candidates, installed: Set(installed.map(\.manifest.name)), excluding: bundled)
    }

    static func importCandidates(
        from built: [InstalledRaycastExtension], installed: Set<String>, excluding bundled: RaycastBundledExtensions
    ) -> [RaycastImportCandidate] {
        built.filter { !bundled.contains($0.manifest.name) }.map {
            RaycastImportCandidate(installed: $0, isInstalled: installed.contains($0.manifest.name))
        }
    }

    /// Leftovers are files only, so this process clears them against the disk's own catalog.
    func cleanUp() async -> RaycastExtensionCleanup.Report {
        let installed = Set(installed.map(\.manifest.name)).union(RaycastBundledExtensions.nativeNames)
        let roots = RaycastExtensionCleanup.defaultRoots()
        return await Task.detached(priority: .userInitiated) {
            RaycastExtensionCleanup.clean(installed: installed, in: roots)
        }.value
    }

    func appearance(for name: String) -> RaycastExtensionAppearance? {
        mirrored.appearances[name]
    }

    func setAppearance(_ appearance: RaycastExtensionAppearance?, for name: String) {
        mainApp.send(.setRaycastExtensionAppearance(name, appearance))
    }

    func backgroundInfo(extension name: String, command: String) -> RaycastExtensionCommandMetadata {
        mirrored.commands[RaycastExtensionCommandRef(extensionName: name, commandName: command).entryID]
            ?? RaycastExtensionCommandMetadata()
    }

    func setBackgroundEnabled(_ enabled: Bool, extension name: String, command: String) {
        mainApp.send(
            .setRaycastExtensionBackground(RaycastExtensionCommandRef(extensionName: name, commandName: command), enabled))
    }

    func menuBarIsEnabled(_ reference: RaycastExtensionCommandRef) -> Bool {
        mirrored.commands[reference.entryID]?.menuBarEnabled ?? false
    }

    func setMenuBarEnabled(_ enabled: Bool, reference: RaycastExtensionCommandRef) {
        mainApp.send(.setRaycastExtensionMenuBar(reference, enabled))
    }

    func prepareUUID() async throws {
        try await storage.prepareUUID()
    }

    func preference(extension name: String, key: String) -> RaycastExtensionPreferenceValue? {
        if let edited = editedPreferences[name + "/" + key] { return edited }
        return storage.preference(extension: name, key: key)
    }

    func setPreference(extension name: String, key: String, value: RaycastExtensionPreferenceValue?) {
        editedPreferences[name + "/" + key] = .some(value)
        mainApp.send(.setRaycastExtensionPreference(name, key: key, value))
    }

    @discardableResult
    private func changeCatalog(
        _ call: RaycastExtensionCall, onProgress: @escaping (RaycastExtensionInstaller.Progress) -> Void = { _ in }
    ) async throws -> RaycastExtensionCallResult {
        let result = try await mainApp.callRaycastExtensions(call) { event in
            if case .installing(let progress) = event { onProgress(progress) }
        }
        await rescan()
        return result
    }
}
