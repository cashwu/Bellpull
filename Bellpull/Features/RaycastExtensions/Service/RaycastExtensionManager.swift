import AppKit
import BellpullKit
import Foundation

enum RaycastExtensionSessionState: Equatable {
    case idle
    case launching
    case rendered(RaycastRenderTree)
    case failed(String)
    case needsPreferences(String)
    /// A no-view command that ran to completion.
    case finished
}

/// Owns the installed set, the runtime and the running command.
@MainActor
@Observable
final class RaycastExtensionManager: RaycastExtensionRuntimeDelegate, RaycastExtensionHostContext {
    private(set) var installed: [InstalledRaycastExtension] = []
    /// The store's newer version of each installed extension that has one, keyed by manifest name.
    private(set) var updates: [String: RaycastExtensionListing] = [:]
    private(set) var updating: Set<String> = []
    private(set) var menuBars: RaycastExtensionMenuBarManager?
    private(set) var state: RaycastExtensionSessionState = .idle
    private(set) var running: RaycastExtensionCommandRef?
    /// The command waits on a browser sign-in; resetting the palette now would end it.
    var isSigningIn: Bool { bridge.isSigningIn }
    var isRunningViewCommand: Bool {
        guard let running, let owner = extensionNamed(running.extensionName) else { return false }
        return owner.command(named: running.commandName)?.mode == .view
    }
    /// Toasts the running command asked for, newest last.
    private(set) var toasts: [RaycastExtensionToast] = []
    /// Depth of the extension's own navigation stack; >1 means Escape should pop rather than close.
    private(set) var navigationDepth = 1
    /// Each search-bar dropdown's choice, keyed by node so a pushed screen keeps its own.
    private(set) var accessoryValues: [Int: String] = [:]

    /// Controls JavaScript extensions only. Built-in Swift commands have their own approval.
    private(set) var isEnabled = false
    /// Whether the commands reach the launcher at all; independent of `isEnabled`.
    private(set) var showsInLauncher = true

    @ObservationIgnored var deliverIdentifiers: ((String, Bool, Int) -> Void)?
    @ObservationIgnored var confirmClearIdentifiers: (() async -> Bool)?
    private var nativeStore: NativeExtensionStore?
    @ObservationIgnored var speedCLI: SpeedtestCLI?
    @ObservationIgnored var copySpeedSummary: ((String) -> Void)?
    @ObservationIgnored var openSpeedResult: ((URL) -> Void)?
    @ObservationIgnored var confirmClearSpeedtest: (() async -> Bool)?
    @ObservationIgnored var requestSpeedConsent: (() async -> Bool)?
    private var speedWork: Task<Void, Never>?
    private var speedRows = [SpeedtestCommand.Result]()
    private var speedSessionGrant: UUID?
    @ObservationIgnored var safariEnvironment: SafariEnvironment?
    @ObservationIgnored var imageEnvironment: ImageEnvironment?
    private var imageSession: ImageModificationSession?
    private var imageOwner: InstalledRaycastExtension?
    private var safariOwner: InstalledRaycastExtension?
    private var safariSession: SafariSession?
    private var speedtestOwner: InstalledRaycastExtension?
    private var uuidOwner: InstalledRaycastExtension?
    private var uuidLink: ProcessLink<UUIDCommand, UUIDCommand.Reply>?
    private var uuidRecords: [UUIDHistoryEntry] = []
    private var uuidWork: Task<Void, Never>?
    private var clearUUIDTask: Task<Void, Never>?

    func syncNativeApprovals(_ store: NativeExtensionStore) {
        nativeStore = store
        let safariWasViewing = isRunningViewCommand
        imageOwner = store.canRunImage() ? bundled.imageModification : nil
        if running?.extensionName == "sips", imageOwner == nil || imageSession?.grant != store.imageGrant {
            claim += 1
            resetSessionState()
            if safariWasViewing { coordinator?.closeMainWindow() }
        }
        safariOwner = store.canRunSafari() ? bundled.safari : nil
        if running?.extensionName == "safari", safariOwner == nil || safariSession?.grant != store.safariGrant {
            claim += 1
            resetSessionState()
            if safariWasViewing { coordinator?.closeMainWindow() }
        }
        speedtestOwner = store.canRunSpeedtest() ? bundled.speedtest : nil
        // Settings can revoke and approve again before the main process receives either notification.
        if running?.extensionName == "speedtest", speedtestOwner == nil || speedSessionGrant != store.speedGrant {
            claim += 1
            resetSessionState()
            coordinator?.closeMainWindow()
        }
        uuidOwner = store.canRunUUID() ? bundled.uuidGenerator : nil
        if uuidOwner == nil, running?.extensionName == "uuid-generator" {
            claim += 1
            let wasViewing = running?.commandName == "viewHistory"
            resetSessionState()
            if wasViewing { coordinator?.closeMainWindow() }
        }
        publishLauncherEntries()
    }

    private var available: [InstalledRaycastExtension] {
        installed + [uuidOwner, speedtestOwner, safariOwner, imageOwner].compactMap { $0 }
    }

    let storage: RaycastExtensionStorage
    /// Extension-scoped state the launcher and Settings read through here, like `storage`.
    let appearances: RaycastExtensionAppearanceStore
    private let locations: RaycastExtensionLocations
    private let bundled: RaycastBundledExtensions
    private let temporaryDirectory: URL
    private let commandMetadata: RaycastExtensionCommandMetadataStore
    private let storeVersions: RaycastExtensionVersionStore
    @ObservationIgnored private let runtime: RaycastExtensionRuntime
    @ObservationIgnored private let bridge: RaycastExtensionHostBridge
    @ObservationIgnored private weak var appIndex: AppIndex?
    @ObservationIgnored private weak var coordinator: RaycastExtensionCoordinator?

    /// The entry ids an uninstall or a deploy invalidated, so another feature can drop what it keyed to them.
    @ObservationIgnored var onDidUninstall: (([String]) -> Void)?

    @ObservationIgnored private var sessionID: String?
    /// Moves with every run and stop, so a run that waited knows whether it is still the latest.
    @ObservationIgnored private var claim = 0
    /// The last command still ending. What it writes meanwhile is its own, so the next one waits.
    @ObservationIgnored private var teardown: Task<Void, Never>?
    @ObservationIgnored private var backgroundTeardown: Task<Void, Never>?
    @ObservationIgnored private var backgroundSessionID: String?
    @ObservationIgnored private var backgroundRef: RaycastExtensionCommandRef?
    @ObservationIgnored private var backgroundContinuation:
        (session: String, continuation: CheckedContinuation<Bool, Never>)?
    /// A run can settle before anything waits for it.
    @ObservationIgnored private var backgroundOutcome: Bool?
    @ObservationIgnored private var backgroundFailure: String?
    @ObservationIgnored private var backgroundTask: Task<Void, Never>?
    @ObservationIgnored private var nextToastID = 1
    @ObservationIgnored private var searchState = RaycastExtensionSearchState()

    init(
        clipboardStore: ClipboardStore, bundled: RaycastBundledExtensions,
        locations: RaycastExtensionLocations = .standard,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory, defaults: UserDefaults = .standard
    ) {
        self.locations = locations
        self.bundled = bundled
        self.temporaryDirectory = temporaryDirectory
        appearances = RaycastExtensionAppearanceStore(defaults: defaults)
        commandMetadata = RaycastExtensionCommandMetadataStore(fileURL: locations.commandMetadata)
        storeVersions = RaycastExtensionVersionStore(fileURL: locations.storeVersions)
        storage = RaycastExtensionStorage(directory: locations.storage)
        bridge = RaycastExtensionHostBridge(clipboardStore: clipboardStore)
        runtime = RaycastExtensionRuntime(hostAPI: bridge)
        bridge.context = self
    }

    /// Wires collaborators only; the coordinator decides whether anything scans.
    func start(appIndex: AppIndex, coordinator: RaycastExtensionCoordinator?) {
        self.appIndex = appIndex
        self.coordinator = coordinator
        safariEnvironment = coordinator?.safariEnvironment
        deliverIdentifiers = { [weak coordinator] in coordinator?.deliverIdentifiers($0, paste: $1, quantity: $2) }
        confirmClearIdentifiers = { [weak coordinator] in await coordinator?.confirmClearUUIDHistory() ?? false }
        copySpeedSummary = { [weak coordinator] in coordinator?.copySpeedtest($0) }
        openSpeedResult = { NSWorkspace.shared.open($0) }
        confirmClearSpeedtest = { [weak coordinator] in await coordinator?.confirmClearSpeedtest() ?? false }
        requestSpeedConsent = { [weak coordinator] in await coordinator?.requestSpeedConsent() ?? false }
        storage.onImageFailure = { [weak coordinator] in
            coordinator?.showHUD(String(localized: "Couldn’t read or save image preferences."))
        }
        storage.onSafariFailure = { [weak coordinator] in
            coordinator?.showHUD(String(localized: "Couldn’t read or save Safari preferences."))
        }
        storage.onSpeedtestFailure = { [weak coordinator] in
            coordinator?.showHUD(String(localized: "Couldn’t read or save Speedtest history."))
        }
        storage.onUUIDStorageFailure = { [weak coordinator] in
            coordinator?.showHUD(String(localized: "Couldn’t read or save UUID history."))
        }
        runtime.setDelegate(self)
        // Not gated on `isEnabled`: a stranded workspace is ours whether or not the feature is on.
        let temp = temporaryDirectory
        Task.detached(priority: .utility) { RaycastExtensionCleanup.sweepWorkspaces(in: temp) }
    }

    // MARK: - The switches

    /// Idempotent both ways, so launch and the switch are the same call.
    func setEnabled(_ enabled: Bool) async {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        guard enabled else {
            menuBars?.stop()
            menuBars = nil
            backgroundTask?.cancel()
            backgroundTask = nil
            installed = []
            publishLauncherEntries()
            await abortBackgroundRun()
            if !RaycastBundledExtensions.nativeNames.contains(running?.extensionName ?? "") { await stop() }
            return
        }
        if let coordinator {
            menuBars = RaycastExtensionMenuBarManager(
                storage: storage,
                commandMetadata: commandMetadata,
                supportDirectory: locations.support,
                makeExecution: { [weak self, weak coordinator] owner, command, type in
                    guard let self, let coordinator else { return nil }
                    let host = RaycastExtensionMenuBarHost(
                        owner: owner, command: command, launchType: type, storage: self.storage,
                        manager: self, coordinator: coordinator)
                    let bridge = self.bridge.scoped(to: host)
                    return .init(
                        runtime: RaycastExtensionRuntime(
                            hostAPI: bridge,
                            priority: type == .background ? .utility : .userInitiated),
                        stop: {
                            bridge.context = nil
                        }, enableInteraction: { host.enableInteraction() })
                },
                onError: { [weak coordinator] message, owner, needsPreferences in
                    coordinator?.showHUD(message)
                    if needsPreferences { coordinator?.showExtensionSettings(for: owner) }
                })
        }
        await deployBundled()
        await refresh()
        ensureBackgroundLoop()
    }

    /// Acts on the result even if the switch moved meanwhile: the files it speaks of are gone.
    private func deployBundled() async {
        let (bundled, directory) = (bundled, locations.extensions)
        let result = await Task.detached(priority: .userInitiated) { bundled.deploy(into: directory) }.value
        result.deployed.forEach(untrack)
        for name in result.retired.extensionNames {
            untrack(name)
            commandMetadata.removeAll(extension: name)
            appearances.set(nil, for: name)
        }
        if !result.retired.entryIDs.isEmpty { onDidUninstall?(result.retired.entryIDs) }
        if !result.failed.isEmpty { coordinator?.reportDeployFailures(result.failed) }
    }

    func setShowsInLauncher(_ shows: Bool) {
        guard shows != showsInLauncher else { return }
        showsInLauncher = shows
        publishLauncherEntries()
    }

    // MARK: - Installed set

    func refresh() async {
        guard isEnabled else { return }
        let directory = locations.extensions
        let found = await Task.detached(priority: .utility) {
            RaycastExtensionCatalog.scan(in: directory).filter { !RaycastBundledExtensions.nativeNames.contains(RaycastExtensionCatalog.nameKey($0.id)) }
        }.value
        guard isEnabled else { return }
        if found != installed {
            installed = found
            publishLauncherEntries()
            restartBackgroundLoop()
        }
        menuBars?.synchronize(found)
    }

    /// Ships with the app, so it can be neither removed nor replaced.
    func isBuiltIn(_ name: String) -> Bool { bundled.contains(name) }

    func extensionNamed(_ name: String) -> InstalledRaycastExtension? {
        available.first { $0.manifest.name == name }
    }

    /// Built from the installed set, not `AppIndex`: a shortcut can fire before a row ever exists.
    func launcherEntry(forEntryID entryID: String) -> AppEntry? {
        guard let reference = RaycastExtensionCommandRef(entryID: entryID),
            let owner = extensionNamed(reference.extensionName),
            let command = owner.command(named: reference.commandName)
        else { return nil }
        return entry(for: command, in: owner)
    }

    private func publishLauncherEntries() {
        let entries = ((isEnabled && showsInLauncher ? installed : []) + [uuidOwner, speedtestOwner, safariOwner, imageOwner].compactMap { $0 })
            .flatMap { owner in owner.manifest.commands.map { entry(for: $0, in: owner) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        appIndex?.setRaycastCommands(entries)
    }

    /// One command as a row; a chosen appearance replaces the shipped icon for all of them.
    private func entry(for command: RaycastExtensionCommand, in owner: InstalledRaycastExtension) -> AppEntry {
        let appearance = appearances.appearance(for: owner.manifest.name)
        let reference = RaycastExtensionCommandRef(
            extensionName: owner.manifest.name, commandName: command.name)
        let metadata = commandMetadata.metadata(
            extension: owner.manifest.name, command: command.name)
        // A dropped `interval` retires the dot with it, however stale the stored flag is.
        let schedulable = RaycastExtensionRefreshPolicy.isSchedulable(
            mode: command.mode, interval: command.interval)
        let native = owner.id == "uuid-generator"
        let title = native ? String(localized: "UUID Generator") : owner.title
        var entry = AppEntry(
            id: reference.entryID,
            name: command.displayTitle(owner: owner.id),
            url: owner.directory,
            bundleID: nil,
            kind: .raycastCommand,
            subtitle: RaycastExtensionRefreshPolicy.displaySubtitle(
                manifest: command.subtitle, override: metadata.subtitle, ownerTitle: title),
            keywords: command.keywords,
            iconOverride: icon(for: command, in: owner, appearance: appearance),
            backgroundRefresh: RaycastExtensionRefreshPolicy.indicator(
                schedulable: schedulable, backgroundEnabled: metadata.backgroundEnabled,
                lastError: metadata.lastError),
            ownerName: title, installedAt: owner.installedAt)
        if RaycastBundledExtensions.nativeNames.contains(owner.id) { entry.addAlternateTitle(command.title) }
        return entry
    }

    /// Persist and re-publish, so rows change under the user rather than on the next scan.
    func setAppearance(_ appearance: RaycastExtensionAppearance?, for extensionName: String) {
        appearances.set(appearance, for: extensionName)
        publishLauncherEntries()
    }

    private func icon(
        for command: RaycastExtensionCommand, in owner: InstalledRaycastExtension,
        appearance: RaycastExtensionAppearance?
    ) -> EntryIcon {
        if let appearance {
            return .tile(symbol: appearance.symbol, tint: SettingsTab.raycastExtensions.tint)
        }
        guard let path = commandIconPath(command, in: owner) ?? owner.iconPath else {
            return .symbol("puzzlepiece.extension")
        }
        // Stamped, so an update that ships new artwork retires the cached bitmap.
        return .image(path: path, stamp: owner.revision)
    }

    private func commandIconPath(_ command: RaycastExtensionCommand, in owner: InstalledRaycastExtension) -> String? {
        guard let icon = command.icon else { return nil }
        let candidate = owner.directory.appendingPathComponent("assets").appendingPathComponent(icon)
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate.path : nil
    }

    // MARK: - Install / uninstall

    func install(from source: URL) async throws {
        untrack(
            try RaycastExtensionCatalog.install(
                from: source, in: locations.extensions, excluding: bundled
            ).manifest.name)
        await refresh()
    }

    func install(
        _ listing: RaycastExtensionListing,
        onProgress: @Sendable @escaping (RaycastExtensionInstaller.Progress) -> Void
    ) async throws {
        try await installFromStore(listing, onProgress: onProgress)
        await refresh()
    }

    /// Progress is reported per step: building from source can take minutes.
    @discardableResult
    func install(
        _ source: RaycastExtensionGitHubSource, packageManager: RaycastExtensionPackageManager,
        additionalSearchPaths: [String],
        onProgress: @Sendable @escaping (RaycastExtensionInstaller.Progress) -> Void
    ) async throws -> InstalledRaycastExtension {
        let installer = RaycastExtensionInstaller(
            directory: locations.extensions, excluding: bundled, packageManager: packageManager,
            additionalSearchPaths: additionalSearchPaths)
        let installed = try await installer.install(source, onProgress: onProgress)
        untrack(installed.manifest.name)
        await refresh()
        return installed
    }

    /// Refreshes once at the end, and returns what failed so the pane can name it.
    @discardableResult
    func importAllFromRaycast(
        _ candidates: [InstalledRaycastExtension], onProgress: (Int) -> Void = { _ in }
    ) async -> [String] {
        var failed: [String] = []
        for (index, candidate) in candidates.enumerated() {
            do {
                let name = try RaycastExtensionCatalog.install(
                    from: candidate.directory, in: locations.extensions, excluding: bundled
                ).manifest.name
                storeVersions.record(nil, for: name)
                updates[name] = nil
            } catch {
                failed.append(candidate.title)
            }
            onProgress(index + 1)
        }
        await refresh()
        return failed
    }

    // MARK: - Updates

    /// A built-in one can still have a store record: a failed deploy leaves the store's copy in place.
    var updatable: [RaycastExtensionManifest] {
        let tracked = storeVersions.tracked
        return installed.map(\.manifest).filter { tracked.contains($0.name) && !isBuiltIn($0.name) }
    }

    /// Asked when Settings opens; a lookup that fails is skipped rather than reported.
    func checkForUpdates() async {
        guard isEnabled else { return }
        let lookups = updatable
        let client = RaycastExtensionStoreClient()
        let latest = await withTaskGroup(of: RaycastExtensionListing?.self) { group in
            for manifest in lookups {
                let (handle, name) = (manifest.storeHandle, manifest.name)
                group.addTask { try? await client.lookup(handle: handle, name: name) }
            }
            var found: [RaycastExtensionListing] = []
            for await listing in group {
                if let listing { found.append(listing) }
            }
            return found
        }
        guard !Task.isCancelled else { return }
        updates = Dictionary(
            storeVersions.reconcile(with: latest).map { ($0.name, $0) }, uniquingKeysWith: { $1 })
    }

    /// One at a time, like an import; returns the titles that failed so the pane can name them.
    func update(_ names: [String]) async -> [String] {
        updating.formUnion(names)
        var failed: [String] = []
        for name in names {
            defer { updating.remove(name) }
            guard let listing = updates[name] else { continue }
            do {
                try await installFromStore(listing, onProgress: { _ in })
            } catch {
                failed.append(listing.title)
            }
        }
        await refresh()
        return failed
    }

    /// Replaces only the extension's directory, so its preferences and storage carry over.
    private func installFromStore(
        _ listing: RaycastExtensionListing,
        onProgress: @Sendable @escaping (RaycastExtensionInstaller.Progress) -> Void
    ) async throws {
        let installed = try await RaycastExtensionInstaller(directory: locations.extensions, excluding: bundled)
            .install(listing, onProgress: onProgress)
        storeVersions.record(listing.commitSHA, for: installed.manifest.name)
        updates[installed.manifest.name] = nil
    }

    /// A folder or GitHub install is the user's own copy, so the store has nothing to offer it.
    private func untrack(_ name: String) {
        storeVersions.forget(name)
        updates[name] = nil
    }

    /// Takes everything keyed to it: files, storage, icon, and its shortcuts.
    func uninstall(_ installedExtension: InstalledRaycastExtension) async {
        guard !isBuiltIn(installedExtension.manifest.name) else { return }
        menuBars?.remove(extensionName: installedExtension.manifest.name)
        if running?.extensionName == installedExtension.manifest.name { await stop() }
        if backgroundRef?.extensionName == installedExtension.manifest.name {
            await abortBackgroundRun()
        }
        // Gone from the set before its files, so a run still unwinding records nothing for it.
        installed.removeAll { $0.manifest.name == installedExtension.manifest.name }
        publishLauncherEntries()
        try? RaycastExtensionCatalog.uninstall(installedExtension, in: locations)
        storage.removeAll(extension: installedExtension.manifest.name)
        commandMetadata.removeAll(extension: installedExtension.manifest.name)
        untrack(installedExtension.manifest.name)
        appearances.set(nil, for: installedExtension.manifest.name)
        onDidUninstall?(installedExtension.commandEntryIDs)
        await refresh()
    }

    // MARK: - Running a command

    func resolve(_ entry: AppEntry) -> (InstalledRaycastExtension, RaycastExtensionCommand)? {
        guard let reference = RaycastExtensionCommandRef(entryID: entry.id),
            let owner = extensionNamed(reference.extensionName),
            let command = owner.command(named: reference.commandName)
        else { return nil }
        return (owner, command)
    }

    func targetsImageModification(_ link: RaycastExtensionDeepLink) -> Bool {
        link.extensionName.lowercased() == "sips" && link.ownerOrAuthor?.hasPrefix("@") != true
    }

    func targetsSafari(_ link: RaycastExtensionDeepLink) -> Bool {
        link.extensionName.lowercased() == "safari" && link.ownerOrAuthor?.hasPrefix("@") != true
    }

    func targetsSpeedtest(_ link: RaycastExtensionDeepLink) -> Bool {
        link.extensionName.lowercased() == "speedtest" && link.ownerOrAuthor?.hasPrefix("@") != true
    }

    func targetsUUIDGenerator(_ link: RaycastExtensionDeepLink) -> Bool {
        link.extensionName.lowercased() == "uuid-generator" && link.ownerOrAuthor?.hasPrefix("@") != true
    }

    private func deepLinkOwner(_ link: RaycastExtensionDeepLink) -> InstalledRaycastExtension? {
        // Never redirect a legacy UUID link to a scoped install when approval is absent, or vice versa.
        if targetsUUIDGenerator(link) { return uuidOwner }
        if targetsImageModification(link) { return imageOwner }
        if targetsSafari(link) { return safariOwner }
        if targetsSpeedtest(link) { return speedtestOwner }
        if RaycastBundledExtensions.nativeNames.contains(link.extensionName.lowercased()) {
            return installed.first { $0.id.lowercased() == link.extensionCandidates.first?.lowercased() }
        }
        let candidates = available.filter { link.matches(manifestName: $0.manifest.name) }
        return link.extensionCandidates.lazy.compactMap({ want in
            candidates.first { $0.manifest.name.lowercased() == want.lowercased() }
        }).first ?? candidates.first
    }

    func resolve(_ link: RaycastExtensionDeepLink) -> (InstalledRaycastExtension, RaycastExtensionCommand)? {
        guard let owner = deepLinkOwner(link),
            let command = owner.manifest.commands.first(where: {
                $0.name.lowercased() == link.commandName.lowercased()
            })
        else { return nil }
        return (owner, command)
    }

    func run(
        _ owner: InstalledRaycastExtension, command: RaycastExtensionCommand, arguments: [String: String] = [:],
        fallbackText: String? = nil, launchType: RaycastExtensionLaunchType = .userInitiated,
        launchContext: [String: RaycastRenderValue] = [:]
    ) async {
        if owner.id == "sips" {
            guard imageOwner == owner, let store = nativeStore, let grant = store.imageGrant,
                  store.canRunImage(), let kind = ImageModificationCommand(rawValue: command.name),
                  owner.command(named: command.name) == command else { return }
            claim += 1
            let current = claim
            await tearDown()
            guard current == claim, !Task.isCancelled, store.imageGrant == grant, store.canRunImage() else { return }
            running = RaycastExtensionCommandRef(extensionName: owner.id, commandName: command.name)
            state = .launching
            var options = storage.resolvedPreferences(extension: owner.id,
                schemas: owner.manifest.preferences + command.preferences).mapValues { $0.stringValue }
            for argument in command.arguments {
                if let value = arguments[argument.name], !value.isEmpty { options[argument.name] = value }
            }
            if kind == .convert, let format = launchContext["convertTo"]?.stringValue {
                options["format"] = format.lowercased()
            }
            if kind == .create {
                options["width"] = launchContext["imageWidth"]?.stringValue
                options["height"] = launchContext["imageHeight"]?.stringValue
                if let pattern = launchContext["imagePattern"]?.objectValue, let name = pattern["name"]?.stringValue {
                    options["pattern"] = name.hasPrefix("#") ? "Solid" : name
                    if name.hasPrefix("#") { options["color"] = name }
                }
            }
            options["hexcolor"] = options["hexcolor"] ?? options["defaultPadColor"]
            options["bgcolor"] = options["bgcolor"] ?? options["defaultBgColor"]
            options["crop"] = options["crop"].map { $0 == "no" ? "false" : "true" } ?? options["cropByDefault"]
            let environment = imageEnvironment ?? .live { [weak coordinator] count in
                await coordinator?.confirmImageReplacement(count) ?? false
            }
            let session = ImageModificationSession(store: store, grant: grant, environment: environment,
                assets: owner.directory.appending(path: "assets"), command: kind, options: options) { [weak self] next in
                guard let self, claim == current else { return }
                state = next
                switch next {
                case .finished, .idle, .failed:
                    running = nil
                    imageSession = nil
                    if command.mode == .view { coordinator?.closeMainWindow() }
                    if case .failed(let message) = next { coordinator?.showHUD(message) }
                    if next == .finished { coordinator?.showHUD(String(localized: "Image processing complete")) }
                default: break
                }
            }
            imageSession = session
            session.start()
            return
        }
        if owner.id == "safari" {
            guard let environment = safariEnvironment, safariOwner == owner, let store = nativeStore,
                  let grant = store.safariGrant, store.canRunSafari(), let kind = SafariCommand(rawValue: command.name),
                  owner.command(named: command.name) == command else { return }
            claim += 1
            let current = claim
            await tearDown()
            guard current == claim, !Task.isCancelled, store.safariGrant == grant, store.canRunSafari() else { return }
            running = RaycastExtensionCommandRef(extensionName: owner.id, commandName: command.name)
            state = .launching
            let session = SafariSession(environment: environment, store: store, grant: grant, storage: storage,
                command: kind, options: storage.resolvedPreferences(extension: owner.id,
                    schemas: owner.manifest.preferences + command.preferences),
                update: { [weak self] next in
                    guard let self, claim == current else { return }
                    state = next
                    if !kind.isView {
                        running = nil
                        safariSession = nil
                        if case .failed(let message) = next { coordinator?.showHUD(message) }
                    }
                }, message: { [weak self] in self?.coordinator?.showHUD($0) },
                dismiss: { [weak self] in self?.coordinator?.closeMainWindow() })
            safariSession = session
            session.start(query: fallbackText ?? "")
            return
        }
        if owner.id == "speedtest" {
            guard speedtestOwner == owner, let grant = nativeStore?.speedGrant, nativeStore?.canRunSpeedtest() == true,
                  let kind = SpeedtestCommand(rawValue: command.name) else { return }
            claim += 1
            let current = claim
            await tearDown()
            guard current == claim, !Task.isCancelled, nativeStore?.speedGrant == grant,
                  nativeStore?.canRunSpeedtest() == true else { return }
            speedSessionGrant = grant
            running = RaycastExtensionCommandRef(extensionName: owner.id, commandName: command.name)
            state = .launching
            if kind == .history { loadSpeedHistory() }
            else { startSpeedtest() }
            return
        }
        if owner.id == "uuid-generator" {
            guard let uuidOwner, uuidOwner == owner, nativeStore?.canRunUUID() == true else { return }
            claim += 1
            let current = claim
            await tearDown()
            guard current == claim, !Task.isCancelled, nativeStore?.canRunUUID() == true else { return }
            running = RaycastExtensionCommandRef(extensionName: owner.id, commandName: command.name)
            state = .launching
            do { try await storage.prepareUUID() }
            catch is CancellationError {
                if claim == current { resetSessionState() }
                return
            } catch {
                if claim == current { failUUID(String(localized: "Couldn’t read or save UUID history.")) }
                return
            }
            guard current == claim else { return }
            guard !Task.isCancelled, nativeStore?.canRunUUID() == true else { return resetSessionState() }
            runUUID(command, arguments: arguments)
            return
        }
        guard isEnabled else { return }
        if command.mode == .menuBar || (command.mode == .noView && launchType == .background) {
            menuBars?.run(
                owner, command: command, arguments: arguments, type: launchType, context: launchContext)
            return
        }
        claim += 1
        let claim = claim
        await tearDown()
        guard isEnabled, claim == self.claim else { return }
        let schemas = owner.manifest.preferences + command.preferences
        let missing = storage.missingRequiredPreferences(
            extension: owner.manifest.name, schemas: schemas)
        guard missing.isEmpty else {
            running = RaycastExtensionCommandRef(
                extensionName: owner.manifest.name, commandName: command.name)
            state = .needsPreferences(
                RaycastExtensionLaunchError.missingPreferences(missing).localizedDescription)
            return
        }
        guard let bundle = owner.bundleURL(for: command) else {
            running = RaycastExtensionCommandRef(
                extensionName: owner.manifest.name, commandName: command.name)
            state = .failed(RaycastExtensionLaunchError.notBuilt(command.title).localizedDescription)
            return
        }

        running = RaycastExtensionCommandRef(extensionName: owner.manifest.name, commandName: command.name)
        navigationDepth = 1
        state = .launching
        // Claimed before the next wait, so a stop or a newer run meanwhile ends this one.
        let session = UUID().uuidString
        sessionID = session

        // The runtime holds one context: a background tick in flight yields to the manual run.
        await abortBackgroundRun()
        guard sessionID == session else { return }

        // Raycast activates the schedule on first manual open; the run itself is the first refresh.
        if RaycastExtensionRefreshPolicy.isSchedulable(mode: command.mode, interval: command.interval) {
            commandMetadata.activateBackgroundRefresh(
                extension: owner.manifest.name, command: command.name, now: Date())
            restartBackgroundLoop()
        }

        let supportPath = locations.support(for: owner.manifest.name)
        try? FileManager.default.createDirectory(at: supportPath, withIntermediateDirectories: true)

        do {
            // No-op while a context is already up; after `stop()` this builds a fresh one.
            try await runtime.boot(config: .current(supportDirectory: supportPath))
        } catch {
            if sessionID == session { state = .failed(error.localizedDescription) }
            return
        }

        // Reading a few hundred KB of bundle is IO; keep it off the main actor.
        let code = await Task.detached(priority: .userInitiated) {
            (try? String(contentsOf: bundle, encoding: .utf8)) ?? ""
        }.value
        guard sessionID == session else { return }
        guard !code.isEmpty else {
            state = .failed(RaycastExtensionLaunchError.notBuilt(command.title).localizedDescription)
            return
        }

        let context = makeLaunchContext(
            owner: owner, command: command, arguments: arguments, supportPath: supportPath,
            fallbackText: fallbackText,
            launchType: command.mode == .view ? .userInitiated : launchType,
            launchContext: launchContext)

        await runtime.start(
            session: session, code: code, file: bundle, mode: command.mode, context: context)
    }

    private func makeLaunchContext(
        owner: InstalledRaycastExtension, command: RaycastExtensionCommand, arguments: [String: String],
        supportPath: URL, fallbackText: String? = nil, launchType: RaycastExtensionLaunchType,
        launchContext: [String: RaycastRenderValue] = [:]
    ) -> RaycastExtensionLaunchContext {
        let schemas = owner.manifest.preferences + command.preferences
        return RaycastExtensionLaunchContext(
            extensionName: owner.manifest.name,
            extensionTitle: owner.title,
            commandName: command.name,
            commandMode: command.mode,
            assetsPath: owner.assetsPath,
            supportPath: supportPath.path,
            preferences: storage.resolvedPreferences(
                extension: owner.manifest.name, schemas: schemas),
            caches: storage.caches(extension: owner.manifest.name),
            formValues: storage.formValues(extension: owner.manifest.name, command: command.name),
            arguments: command.completeArguments(arguments),
            fallbackText: fallbackText,
            launchType: launchType,
            isDarkAppearance: NSApp.effectiveAppearance.isDark,
            launchContext: launchContext)
    }

    func stop() async {
        claim += 1
        await tearDown()
    }

    /// For the command or its screen leaving by itself: one it launched on the way out still runs.
    func stopCurrent() async {
        if let teardown { return await teardown.value }
        await stop()
    }

    private func tearDown() async {
        guard let session = sessionID else {
            if let teardown { await teardown.value } else { resetSessionState() }
            return
        }
        sessionID = nil
        let ending = Task {
            await runtime.stop(session: session)
            // Discard the context outright, so nothing left behind reaches the next run.
            runtime.shutdown()
            // A timer can turn between the two, and what it wrote is still this command's.
            await runtime.drain()
            storage.flush()
            resetSessionState()
            teardown = nil
        }
        teardown = ending
        await ending.value
    }

    private func startSpeedtest() {
        guard speedWork == nil, let store = nativeStore, let grant = store.speedGrant, store.canRunSpeedtest() else { return }
        // Live operation remains disabled pending review of the CLI terms. Only tests supply a fixture.
        guard let cli = speedCLI else {
            state = .failed(String(localized: "Live speed tests are unavailable pending licensing review."))
            return
        }
        state = .launching
        speedWork = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { speedWork = nil } }
            do {
                let version = SpeedtestCLI.version
                if !store.acceptedSpeedtest(version) {
                    let accepted = await requestSpeedConsent?() == true
                    try Task.checkCancellation()
                    guard store.speedGrant == grant, accepted else {
                        speedStatus(String(localized: "Speed test cancelled"), active: false)
                        return
                    }
                    try store.acceptSpeedtest(version)
                }
                speedStatus(String(localized: "Starting speed test…"), active: true)
                let result = try await cli.run(now: { Date() }, authorized: {
                    store.speedGrant == grant && store.acceptedSpeedtest(version)
                }, progress: { [weak self] progress in
                    guard !Task.isCancelled, store.speedGrant == grant, store.acceptedSpeedtest(version) else { return }
                    let text: String
                    switch progress {
                    case .starting: text = String(localized: "Starting speed test…")
                    case .ping(let ms): text = "↔ \(SpeedtestCommand.Result.latency(ms)) ms"
                    case .download(let bps): text = "↓ \(SpeedtestCommand.Result.mbps(bps)) Mbps"
                    case .upload(let bps): text = "↑ \(SpeedtestCommand.Result.mbps(bps)) Mbps"
                    }
                    self?.speedStatus(text, active: true)
                })
                try Task.checkCancellation()
                do {
                    _ = try await storage.speedtestHistory(now: Date(), saving: result) {
                        store.speedGrant == grant && store.acceptedSpeedtest(version)
                    }
                } catch {
                    guard !Task.isCancelled, store.speedGrant == grant, store.acceptedSpeedtest(version) else { return }
                    coordinator?.showHUD(speedHistoryError(error))
                }
                guard !Task.isCancelled, store.speedGrant == grant, store.acceptedSpeedtest(version) else { return }
                speedStatus(result.summary, active: false)
            } catch {
                guard !Task.isCancelled else { return }
                speedStatus(String(localized: "Speed test failed. Check the CLI and history settings."), active: false)
            }
        }
    }

    private func speedStatus(_ text: String, active: Bool) {
        let action = RaycastRenderNode(id: 4, type: "Action", props: [
            "title": .string(active ? String(localized: "Cancel") : String(localized: "Restart Speed Test")),
            "onAction": .handler(active ? "cancel" : "restart")])
        let row = RaycastRenderNode(id: 2, type: "List.Item", props: [
            "title": .string(text), "actions": .node(RaycastRenderNode(id: 3, type: "ActionPanel", children: [action]))])
        state = .rendered(RaycastRenderTree(root: RaycastRenderNode(id: 1, type: "List", children: [row])))
    }

    private func stopSpeedtest() {
        speedWork?.cancel()
        speedWork = nil
        speedRows = []
    }

    private func speedHistoryError(_ error: Error) -> String {
        if error is SpeedtestHistory.Failure {
            return String(localized: "Check Speedtest settings. Use 1–1000 tests and 0–3650 days.")
        }
        return String(localized: "Couldn’t read or save Speedtest history.")
    }

    private func loadSpeedHistory(deleting: Set<String> = [], confirm: Bool = false) {
        guard speedWork == nil else { return }
        speedWork = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { speedWork = nil } }
            if confirm, await confirmClearSpeedtest?() != true { return }
            do {
                if confirm {
                    guard !Task.isCancelled, nativeStore?.canRunSpeedtest() == true else { return }
                    try storage.clearSpeedtestHistory()
                }
                let rows = try await storage.speedtestHistory(now: Date(), deleting: deleting) {
                    nativeStore?.canRunSpeedtest() == true
                }
                let tree = await SpeedtestHistory.render(rows)
                guard !Task.isCancelled, nativeStore?.canRunSpeedtest() == true else { return }
                speedRows = rows
                state = .rendered(tree)
            } catch {
                if !Task.isCancelled { state = .failed(speedHistoryError(error)) }
            }
        }
    }

    private func speedAction(_ handler: String) {
        guard speedSessionGrant == nativeStore?.speedGrant, nativeStore?.canRunSpeedtest() == true else { return }
        if running?.commandName == "index" {
            if handler == "cancel", speedWork != nil {
                stopSpeedtest()
                speedStatus(String(localized: "Speed test cancelled"), active: false)
            } else if handler == "restart" { startSpeedtest() }
            return
        }
        guard speedWork == nil else { return }
        let parts = handler.split(separator: ":")
        guard parts.count == 2, let index = Int(parts[1]), speedRows.indices.contains(index) else { return }
        let row = speedRows[index]
        switch parts[0] {
        case "delete": loadSpeedHistory(deleting: [row.id])
        case "clear": loadSpeedHistory(confirm: true)
        case "copy": copySpeedSummary?(row.summary)
        case "open": if let link = row.resultURL { openSpeedResult?(link) }
        default: break
        }
    }

    private func stopUUID() {
        uuidWork?.cancel()
        uuidWork = nil
        clearUUIDTask?.cancel()
        clearUUIDTask = nil
        uuidLink?.terminate()
        uuidLink = nil
        uuidRecords = []
    }

    private func resetSessionState() {
        imageSession?.work?.cancel()
        imageSession = nil
        safariSession?.work?.cancel()
        safariSession = nil
        speedSessionGrant = nil
        stopSpeedtest()
        stopUUID()
        state = .idle
        running = nil
        toasts = []
        navigationDepth = 1
        accessoryValues = [:]
        searchState = RaycastExtensionSearchState()
    }

    /// Quitting waits for nothing: contexts go, and what commands stored reaches the disk.
    func prepareForTermination() {
        imageSession?.work?.cancel()
        imageSession = nil
        safariSession?.work?.cancel()
        safariSession = nil
        stopSpeedtest()
        stopUUID()
        backgroundTask?.cancel()
        menuBars?.stop()
        if sessionID != nil || backgroundSessionID != nil { runtime.shutdown() }
        storage.flush()
        commandMetadata.flush()
    }

    // MARK: - Background refresh

    func backgroundInfo(extension name: String, command: String) -> RaycastExtensionCommandMetadata {
        commandMetadata.metadata(extension: name, command: command)
    }

    func setBackgroundEnabled(_ enabled: Bool, extension name: String, command: String) {
        commandMetadata.setBackgroundEnabled(enabled, extension: name, command: command)
        if !enabled { commandMetadata.clearBackgroundError(extension: name, command: command) }
        publishLauncherEntries()
        restartBackgroundLoop()
    }

    /// Switching one on runs it: the item it draws is whatever that run renders.
    func setMenuBarEnabled(_ enabled: Bool, reference: RaycastExtensionCommandRef) {
        guard enabled else {
            menuBars?.disable(reference.entryID)
            return
        }
        guard let owner = extensionNamed(reference.extensionName),
            let command = owner.command(named: reference.commandName)
        else { return }
        menuBars?.run(owner, command: command)
    }

    func isBackgroundSchedulable(for entry: AppEntry) -> Bool {
        guard let (_, command) = resolve(entry) else { return false }
        return RaycastExtensionRefreshPolicy.isSchedulable(mode: command.mode, interval: command.interval)
    }

    func isBackgroundEnabled(for entry: AppEntry) -> Bool {
        guard let reference = RaycastExtensionCommandRef(entryID: entry.id) else { return false }
        return commandMetadata.metadata(
            extension: reference.extensionName, command: reference.commandName
        ).backgroundEnabled
    }

    func toggleBackgroundRefresh(for entry: AppEntry) {
        guard let reference = RaycastExtensionCommandRef(entryID: entry.id),
            isBackgroundSchedulable(for: entry)
        else { return }
        let enabled = commandMetadata.metadata(
            extension: reference.extensionName, command: reference.commandName
        ).backgroundEnabled
        setBackgroundEnabled(!enabled, extension: reference.extensionName, command: reference.commandName)
    }

    /// One headless run right now, without touching the enable flag or the palette.
    func refreshNow(_ entry: AppEntry) {
        guard let (owner, command) = resolve(entry),
            RaycastExtensionRefreshPolicy.isSchedulable(mode: command.mode, interval: command.interval)
        else { return }
        let reference = RaycastExtensionCommandRef(
            extensionName: owner.manifest.name, commandName: command.name)
        if let refusal = RaycastExtensionRefreshPolicy.refreshNowRefusal(
            foregroundRunning: running != nil,
            refreshingCommand: backgroundRef?.entryID,
            command: reference.entryID)
        {
            coordinator?.showHUD(refusal)
            return
        }
        Task { [weak self] in
            await self?.runInBackground(owner, command: command)
            self?.restartBackgroundLoop()
        }
    }

    /// Starts the loop once, and only when a command wants it: with nothing enabled there is
    /// no task at all, so an unused schedule costs nothing.
    private func ensureBackgroundLoop() {
        guard isEnabled, backgroundTask == nil, hasEnabledBackgroundCommands else { return }
        backgroundTask = Task { [weak self] in await self?.backgroundLoop() }
    }

    private var hasEnabledBackgroundCommands: Bool {
        schedulableCommands().contains { owner, command in
            commandMetadata.metadata(extension: owner.manifest.name, command: command.name)
                .backgroundEnabled
        }
    }

    private func restartBackgroundLoop() {
        backgroundTask?.cancel()
        backgroundTask = nil
        ensureBackgroundLoop()
    }

    private func backgroundLoop() async {
        try? await Task.sleep(for: .seconds(5))
        while !Task.isCancelled {
            guard isEnabled else { return }
            await runDueBackgroundCommands()
            if Task.isCancelled { return }
            // The last schedule going away stops the loop itself; enabling restarts it.
            guard hasEnabledBackgroundCommands else {
                backgroundTask = nil
                return
            }
            try? await Task.sleep(for: .seconds(nextBackgroundDelay()))
        }
    }

    private func schedulableCommands() -> [(InstalledRaycastExtension, RaycastExtensionCommand)] {
        installed.flatMap { owner in
            owner.manifest.commands.compactMap { command in
                guard
                    RaycastExtensionRefreshPolicy.isSchedulable(mode: command.mode, interval: command.interval)
                else { return nil }
                return (owner, command)
            }
        }
    }

    /// Due commands within one window fire as a batch, so close ticks share a single wakeup.
    private func runDueBackgroundCommands() async {
        guard running == nil, backgroundRef == nil else { return }
        let now = Date()
        let due = schedulableCommands().filter { owner, command in
            let reference = RaycastExtensionCommandRef(
                extensionName: owner.manifest.name, commandName: command.name)
            let metadata = commandMetadata.metadata(
                extension: owner.manifest.name, command: command.name)
            guard metadata.backgroundEnabled, let interval = command.interval else { return false }
            return RaycastExtensionRefreshPolicy.nextDue(
                lastRun: metadata.lastRun, now: now, interval: interval,
                consecutiveFailures: metadata.consecutiveFailures, entryID: reference.entryID)
                <= now.addingTimeInterval(RaycastExtensionRefreshPolicy.coalescingWindow)
        }
        guard !due.isEmpty else { return }
        for (owner, command) in due {
            guard !Task.isCancelled, isEnabled, running == nil else { break }
            await runInBackground(owner, command: command)
        }
    }

    /// Capped, so an install or a toggle surfaces without anyone restarting the loop.
    private func nextBackgroundDelay() -> TimeInterval {
        guard running == nil else { return RaycastExtensionRefreshPolicy.coalescingWindow }
        let now = Date()
        var delay = RaycastExtensionRefreshPolicy.idleHeartbeat
        for (owner, command) in schedulableCommands() {
            let reference = RaycastExtensionCommandRef(
                extensionName: owner.manifest.name, commandName: command.name)
            let metadata = commandMetadata.metadata(
                extension: owner.manifest.name, command: command.name)
            guard metadata.backgroundEnabled, let interval = command.interval else { continue }
            let due = RaycastExtensionRefreshPolicy.nextDue(
                lastRun: metadata.lastRun, now: now, interval: interval,
                consecutiveFailures: metadata.consecutiveFailures, entryID: reference.entryID)
            delay = min(delay, max(due.timeIntervalSince(now), 5))
        }
        return delay
    }

    /// A headless `no-view` run: the palette never moves and no feedback fires, only the subtitle can.
    private func runInBackground(_ owner: InstalledRaycastExtension, command: RaycastExtensionCommand) async {
        guard backgroundRef == nil, running == nil, let interval = command.interval else {
            return
        }
        guard let bundle = owner.bundleURL(for: command) else { return }
        let reference = RaycastExtensionCommandRef(
            extensionName: owner.manifest.name, commandName: command.name)
        let supportPath = locations.support(for: owner.manifest.name)
        try? FileManager.default.createDirectory(at: supportPath, withIntermediateDirectories: true)

        let session = UUID().uuidString
        backgroundSessionID = session
        backgroundRef = reference
        backgroundOutcome = nil
        backgroundFailure = nil
        var succeeded = false
        defer {
            // Gone mid-run means uninstalled: recording would resurrect its storage file.
            if extensionNamed(reference.extensionName) != nil {
                commandMetadata.recordBackgroundResult(
                    extension: reference.extensionName, command: reference.commandName,
                    success: succeeded,
                    error: succeeded ? nil : (backgroundFailure ?? String(localized: "Timed out.")),
                    now: Date())
            }
            // An abort clears these itself, and the next run may already hold them.
            if backgroundSessionID == session {
                backgroundSessionID = nil
                backgroundRef = nil
                backgroundFailure = nil
            }
            publishLauncherEntries()
            storage.flush()
            commandMetadata.flush()
        }

        do {
            try await runtime.boot(config: .current(supportDirectory: supportPath))
        } catch {
            guard backgroundSessionID == session else { return succeeded = true }
            backgroundFailure = error.localizedDescription
            return
        }
        let code = await Task.detached(priority: .utility) {
            (try? String(contentsOf: bundle, encoding: .utf8)) ?? ""
        }.value
        // Preempted while loading: starting now would run in the context the manual run owns.
        guard backgroundSessionID == session else { return succeeded = true }
        guard !code.isEmpty else {
            backgroundFailure = RaycastExtensionLaunchError.notBuilt(command.title).localizedDescription
            return
        }
        let context = makeLaunchContext(
            owner: owner, command: command, arguments: [:], supportPath: supportPath,
            launchType: .background)
        await runtime.start(
            session: session, code: code, file: bundle, mode: command.mode, context: context)
        succeeded = await waitForBackgroundResult(
            session: session, timeout: RaycastExtensionRefreshPolicy.timeout(interval: interval))
        // An abort already tore the session down; touching the runtime here would take the
        // manual run's fresh context with it.
        guard backgroundSessionID == session else { return }
        await abortBackgroundRun()
    }

    private func waitForBackgroundResult(session: String, timeout: TimeInterval) async -> Bool {
        await withTaskGroup(of: Bool.self, returning: Bool.self) { group in
            group.addTask { [weak self] in await self?.backgroundSettled(session: session) ?? false }
            group.addTask { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(timeout))
                } catch {
                    // Cancelling the loop preempts the tick; only a real timeout is a failure.
                    await self?.resumeBackground(session: session, with: true)
                    return true
                }
                await self?.resumeBackground(session: session, with: false)
                return false
            }
            defer { group.cancelAll() }
            return await group.next() ?? false
        }
    }

    /// Suspends until the run settles, times out, or is preempted; `resumeBackground` is every exit.
    private func backgroundSettled(session: String) async -> Bool {
        guard backgroundSessionID == session else { return true }
        if let backgroundOutcome { return backgroundOutcome }
        return await withCheckedContinuation { backgroundContinuation = (session, $0) }
    }

    /// Ends the in-flight background run as a success so its schedule survives the preemption.
    private func abortBackgroundRun() async {
        if let session = backgroundSessionID {
            backgroundSessionID = nil
            backgroundTeardown = Task {
                await runtime.stop(session: session)
                runtime.shutdown()
                await runtime.drain()
                backgroundRef = nil
                backgroundTeardown = nil
                resumeBackground(session: session, with: true)
            }
        }
        await backgroundTeardown?.value
    }

    /// Main-actor serial, so no two of those exits can resume the same continuation.
    private func resumeBackground(session: String, with result: Bool) {
        guard let waiting = backgroundContinuation else {
            if session == backgroundSessionID { backgroundOutcome = backgroundOutcome ?? result }
            return
        }
        guard waiting.session == session else { return }
        backgroundContinuation = nil
        waiting.continuation.resume(returning: result)
    }

    // MARK: - Events from the palette

    func dispatch(handler: String, arguments: [Any] = []) {
        if let imageSession { return imageSession.dispatch(handler) }
        if let safariSession { return safariSession.dispatch(handler, arguments: arguments) }
        if running?.extensionName == "speedtest" { return speedAction(handler) }
        if running?.extensionName == "uuid-generator" {
            uuidAction(handler)
            return
        }
        guard let sessionID else { return }
        let payload = RaycastExtensionRuntime.jsonString(from: arguments)
        Task { await runtime.dispatch(session: sessionID, handler: handler, payload: payload) }
    }

    func searchQueryChanged(to query: String) {
        searchState.queryChanged(to: query)
    }

    func landingSelection(for query: String, rowCount: Int) -> Int {
        searchState.landingSelection(for: query, rowCount: rowCount)
    }

    // MARK: - Search-bar dropdowns

    /// What the dropdown shows: the extension's own `value` when it controls one, else the pick.
    func accessorySelection(_ accessory: RaycastExtensionSearchAccessory) -> String? {
        accessory.controlledValue ?? accessoryValues[accessory.nodeID]
    }

    /// A pick persists where the dropdown asked it to, then tells the extension.
    func chooseAccessorySelection(_ accessory: RaycastExtensionSearchAccessory, value: String) {
        accessoryValues[accessory.nodeID] = value
        if let key = accessory.storageKey, let name = running?.extensionName {
            storage.setAccessoryValue(extension: name, key: key, value: value)
        }
        guard let handler = accessory.onChange else { return }
        dispatch(handler: handler, arguments: [value])
    }

    /// Raycast reports a dropdown's opening choice through `onChange`, and an extension that
    /// filters its rows by that value draws nothing until it arrives. A controlled one needs none.
    private func seedSearchBarAccessory(in tree: RaycastRenderTree) {
        guard
            let accessory = RaycastExtensionSearchAccessory(
                node: tree.activeRoot?.node("searchBarAccessory")),
            accessory.controlledValue == nil, accessoryValues[accessory.nodeID] == nil,
            let value = accessory.initialValue(stored: storedAccessoryValue(accessory))
        else { return }
        accessoryValues[accessory.nodeID] = value
        guard let handler = accessory.onChange else { return }
        dispatch(handler: handler, arguments: [value])
    }

    private func storedAccessoryValue(_ accessory: RaycastExtensionSearchAccessory) -> String? {
        guard let key = accessory.storageKey, let name = running?.extensionName else { return nil }
        return storage.accessoryValue(extension: name, key: key)
    }

    /// Pops the extension's stack; false when there is nothing to pop and the palette should close.
    func popNavigation() async -> Bool {
        guard let sessionID, navigationDepth > 1 else { return false }
        return await runtime.popNavigation(session: sessionID)
    }

    func runToastAction(token: String) {
        Task { await runtime.runToastAction(token: token) }
    }

    // MARK: - RaycastExtensionRuntimeDelegate

    func runtime(_ runtime: RaycastExtensionRuntime, session: String, didRender tree: RaycastRenderTree) {
        guard session == sessionID else { return }
        if let current = coordinator?.extensionSearch,
            let search = searchState.navigate(to: tree.depth, current: current)
        {
            coordinator?.showExtensionSearch(search, tree: tree)
        }
        state = .rendered(tree)
        navigationDepth = tree.depth
        seedSearchBarAccessory(in: tree)
    }

    func runtime(_ runtime: RaycastExtensionRuntime, session: String, didFail message: String) {
        if session == backgroundSessionID {
            backgroundFailure = message
            resumeBackground(session: session, with: false)
            return
        }
        guard session == sessionID else { return }
        state = .failed(message)
    }

    func runtime(_ runtime: RaycastExtensionRuntime, session: String, navigationDepth depth: Int) {
        guard session == sessionID else { return }
        navigationDepth = depth
    }

    func runtime(_ runtime: RaycastExtensionRuntime, session: String, didFinish: Void) {
        if session == backgroundSessionID {
            resumeBackground(session: session, with: true)
            return
        }
        guard session == sessionID else { return }
        // A no-view command is done: the palette is already closing, so just release the session.
        state = .finished
        Task { if sessionID == session { await stop() } }
    }

    func runtime(_ runtime: RaycastExtensionRuntime, log level: String, message: String) {
        #if DEBUG
            print("[extension \(level)] \(message)")
        #endif
    }

    // MARK: - RaycastExtensionHostContext

    var activeExtensionName: String? { backgroundRef?.extensionName ?? running?.extensionName }
    var activeLaunchType: RaycastExtensionLaunchType {
        backgroundRef != nil ? .background : .userInitiated
    }
    var targetApp: NSRunningApplication? { coordinator?.targetApp }
    var applicationURLs: [URL] { coordinator?.applicationURLs ?? [] }

    func dismissForPaste() -> InjectionTarget? { coordinator?.dismissForPaste() }

    func closeMainWindow(clearRootSearch: Bool) {
        coordinator?.closeMainWindow()
    }

    func reopenPalette() {
        coordinator?.reopenPalette(hasRunningCommand: isRunningViewCommand)
    }

    func popToRoot() {
        coordinator?.popExtensionToRoot()
    }

    func clearSearchBar() {
        coordinator?.clearSearchBar()
    }

    func openPreferences(scope: String) {
        guard let running, let owner = extensionNamed(running.extensionName) else { return }
        coordinator?.showExtensionSettings(for: owner)
    }

    /// The running command's row metadata; a missing key leaves the subtitle alone.
    func updateCommandMetadata(subtitle: String?) {
        guard let reference = backgroundRef ?? running else { return }
        updateCommandMetadata(subtitle: subtitle, for: reference)
    }

    func updateCommandMetadata(subtitle: String?, for reference: RaycastExtensionCommandRef) {
        commandMetadata.setSubtitle(
            subtitle, extension: reference.extensionName, command: reference.commandName)
        publishLauncherEntries()
    }

    func present(toast: RaycastExtensionToast) -> Int {
        var stamped = toast
        stamped.id = nextToastID
        nextToastID += 1
        // A no-view command's toast has no palette to appear in, so show a HUD.
        guard coordinator?.isPaletteVisible == true else {
            coordinator?.showHUD(
                [toast.title, toast.message].compactMap { $0 }.joined(separator: " — "))
            return stamped.id
        }
        toasts = [stamped]
        // Non-animated toasts self-dismiss; an animated one stays until the command hides it.
        if stamped.style != .animated { scheduleToastDismissal(id: stamped.id) }
        return stamped.id
    }

    func update(toast id: Int, with toast: RaycastExtensionToast) {
        guard let index = toasts.firstIndex(where: { $0.id == id }) else { return }
        var stamped = toast
        stamped.id = id
        toasts[index] = stamped
        if stamped.style != .animated { scheduleToastDismissal(id: id) }
    }

    func hide(toast id: Int) {
        toasts.removeAll { $0.id == id }
    }

    private func scheduleToastDismissal(id: Int) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.hide(toast: id)
        }
    }

    func showHUD(_ text: String) {
        coordinator?.showHUD(text)
    }

    func confirmAlert(_ alert: RaycastExtensionAlert) async -> Bool {
        await coordinator?.confirmExtensionAlert(alert) ?? false
    }

    func openWithPicker(path: String) async {
        let target = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        let candidates = NSWorkspace.shared.urlsForApplications(toOpen: target)
        guard candidates.count > 1 else {
            NSWorkspace.shared.open(target)
            return
        }
        let offered = Array(candidates.prefix(4))
        let chosen = await coordinator?.chooseApplication(
            for: target.lastPathComponent,
            names: offered.map { $0.deletingPathExtension().lastPathComponent })
        guard let chosen else { return }
        NSWorkspace.shared.open(
            [target], withApplicationAt: offered[chosen],
            configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    /// `launchCommand` from a running command: same extension unless it names another.
    func launch(
        command name: String, extensionName: String?, arguments: [String: String],
        fallbackText: String?, launchType: RaycastExtensionLaunchType, launchContext: [String: RaycastRenderValue]
    ) throws {
        let owningName = extensionName ?? activeExtensionName
        guard let owningName, let owner = extensionNamed(owningName),
            let command = owner.command(named: name)
        else { throw RaycastExtensionLaunchError.unknownCommand(name) }
        guard isEnabled else { throw RaycastExtensionLaunchError.turnedOff }
        guard launchType != .background || command.mode != .view else {
            throw RaycastExtensionLaunchError.unsupported(
                String(localized: "A view command cannot run in the background."))
        }
        coordinator?.runExtensionCommand(
            entry(for: command, in: owner), arguments: arguments, fallbackText: fallbackText,
            launchType: launchType, launchContext: launchContext)
    }

    func launch(_ link: RaycastExtensionDeepLink) throws {
        guard let (owner, command) = resolve(link) else {
            throw RaycastExtensionLaunchError.unknownCommand(link.commandName)
        }
        coordinator?.runExtensionCommand(
            entry(for: command, in: owner), arguments: link.arguments,
            fallbackText: link.fallbackText, launchType: link.launchType,
            launchContext: link.launchContext)
    }
}

// MARK: - Built-in UUID commands

extension RaycastExtensionManager {
    private var pasteUUIDs: Bool {
        storage.preference(extension: "uuid-generator", key: "defaultAction") == .string("paste")
    }

    private func runUUID(_ command: RaycastExtensionCommand, arguments: [String: String]) {
        let name = "uuid-generator"
        do {
            let link = try ProcessLink<UUIDCommand, UUIDCommand.Reply>.spawn(
                HelperExecutable.uuidGenerator, arguments: [], maximum: Hello.maximumFrameBytes, environment: [:])
            uuidLink = link
            link.onClose = { [weak self, weak link] _ in
                guard let self, let link, uuidLink === link else { return }
                failUUID(String(localized: "Couldn’t run UUID Generator"))
            }
            link.onReceive = { [weak self, weak link] reply in
                guard let self, let link, uuidLink === link else { return }
                link.terminate()
                uuidLink = nil
                guard nativeStore?.canRunUUID() == true else { return resetSessionState() }
                uuidWork = Task { [weak self] in
                    guard let self, !Task.isCancelled else { return }
                    await handleUUID(reply, command: command.name)
                    if !Task.isCancelled { uuidWork = nil }
                }
            }
            let namespace = storage.preference(extension: name, key: "uuidNamespace")?.jsonValue as? String ?? ""
            link.start()
            link.send(UUIDCommand(
                command: command.name, arguments: arguments,
                uppercase: storage.preference(extension: name, key: "upperCaseLetters") == .bool(true),
                namespace: namespace,
                base32: storage.preference(extension: name, key: "base32Encoding") == .bool(true)))
        } catch {
            failUUID(String(localized: "Couldn’t run UUID Generator"))
        }
    }

    private func failUUID(_ message: String) {
        stopUUID()
        state = .failed(message)
        if !isRunningViewCommand {
            running = nil
            coordinator?.showHUD(message)
        }
    }

    private func handleUUID(_ reply: UUIDCommand.Reply, command: String) async {
        if let error = reply.failure {
            let message: String = switch error {
            case .count: String(localized: "Enter a whole number from 1 to 10000.")
            case .namespace: String(localized: "Set a valid UUID v5 namespace in Native Extensions.")
            case .name: String(localized: "Enter a UUID name.")
            case .prefix: String(localized: "Invalid TypeID prefix.")
            case .uuid: String(localized: "Invalid UUID.")
            case .typeID: String(localized: "Invalid TypeID.")
            case .unknown: String(localized: "Unknown command")
            }
            return failUUID(message)
        }
        do {
            if command == "viewHistory" {
                let records = try await storage.uuidHistory()
                try Task.checkCancellation()
                await renderUUIDHistory(records)
                return
            }
            let types = ["generate": "uuidV4", "generateV5": "uuidV5", "generateV7": "uuidV7",
                         "generateUlid": "ulid", "generateTypeID": "typeid"]
            if let type = types[command] {
                let timestamp = Date().ISO8601Format(.init(includingFractionalSeconds: true))
                let previous = try await storage.uuidHistory()
                try Task.checkCancellation()
                try await storage.saveUUIDHistory(previous + reply.values.map {
                    UUIDHistoryEntry(uuid: $0, timestamp: timestamp, type: type)
                }) { nativeStore?.canRunUUID() == true }
            }
            guard !Task.isCancelled, nativeStore?.canRunUUID() == true else { return }
            running = nil
            state = .finished
            deliverUUIDs(reply.values, paste: pasteUUIDs)
        } catch {
            if !Task.isCancelled { failUUID(String(localized: "Couldn’t read or save UUID history.")) }
        }
    }

    private func deliverUUIDs(_ values: [String], paste: Bool) {
        guard !values.isEmpty else { return }
        deliverIdentifiers?(values.joined(separator: "\r\n"), paste, values.count)
    }

    private func renderUUIDHistory(_ records: [UUIDHistoryEntry]) async {
        let list = await UUIDHistoryEntry.list(records, paste: pasteUUIDs)
        guard !Task.isCancelled, nativeStore?.canRunUUID() == true else { return }
        uuidRecords = records
        state = .rendered(RaycastRenderTree(root: list))
    }

    private func uuidAction(_ handler: String) {
        guard uuidWork == nil, nativeStore?.canRunUUID() == true, running?.commandName == "viewHistory" else { return }
        if handler == "clear" {
            guard clearUUIDTask == nil else { return }
            clearUUIDTask = Task { [weak self] in
                guard let self else { return }
                let confirmed = await confirmClearIdentifiers?()
                guard !Task.isCancelled else { return }
                clearUUIDTask = nil
                if confirmed == true { replaceUUIDHistory([]) }
            }
        } else if handler == "all" {
            deliverUUIDs(uuidRecords.reversed().map(\.uuid), paste: pasteUUIDs)
        } else {
            let parts = handler.split(separator: ":")
            guard parts.count == 2, let index = Int(parts[1]), uuidRecords.indices.contains(index) else { return }
            if parts[0] == "copy" {
                deliverUUIDs([uuidRecords[index].uuid], paste: false)
            } else if parts[0] == "delete" {
                var next = uuidRecords
                next.remove(at: index)
                replaceUUIDHistory(next)
            }
        }
    }

    private func replaceUUIDHistory(_ next: [UUIDHistoryEntry]) {
        guard nativeStore?.canRunUUID() == true else { return }
        uuidWork = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            defer { if !Task.isCancelled { uuidWork = nil } }
            do {
                try await storage.saveUUIDHistory(next) { nativeStore?.canRunUUID() == true }
                await renderUUIDHistory(next)
            } catch {
                if !Task.isCancelled { coordinator?.showHUD(String(localized: "Couldn’t read or save UUID history.")) }
            }
        }
    }
}

extension RaycastExtensionCommand {
    var speedtestTitle: String {
        name == "history" ? String(localized: "Speed Test History") : String(localized: "Test Internet Speed")
    }

    func displayTitle(owner: String) -> String {
        switch owner {
        case "sips":
            switch name {
            case "flip-horizontally": String(localized: "Flip Images Horizontally")
            case "flip-vertically": String(localized: "Flip Images Vertically")
            case "rotate": String(localized: "Rotate Images")
            case "convert": String(localized: "Convert Images")
            case "resize": String(localized: "Resize Images")
            case "scale": String(localized: "Scale Images")
            case "pad": String(localized: "Pad Images")
            case "apply-filter": String(localized: "Apply Image Filter")
            case "optimize": String(localized: "Optimize Images")
            case "create-image": String(localized: "Create New Image")
            case "strip-exif": String(localized: "Strip Exif Data")
            case "remove-bg": String(localized: "Remove Background")
            case "remove-alpha": String(localized: "Remove Alpha Channel")
            default: title
            }
        case "safari": safariTitle
        case "speedtest": speedtestTitle
        case "uuid-generator": uuidTitle
        default: title
        }
    }

    var uuidTitle: String {
        switch name {
        case "generate": String(localized: "Generate UUIDs")
        case "generateV5": String(localized: "Generate V5 UUIDs")
        case "generateV7": String(localized: "Generate V7 UUIDs")
        case "generateUlid": String(localized: "Generate ULIDs")
        case "generateTypeID": String(localized: "Generate TypeIDs")
        case "parseTypeID": String(localized: "Parse TypeIDs")
        case "formatUuid": String(localized: "Format UUID")
        case "packTypeID": String(localized: "Pack TypeID")
        case "viewHistory": String(localized: "View History")
        default: title
        }
    }
}
