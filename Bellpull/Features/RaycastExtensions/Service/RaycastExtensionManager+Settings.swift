import Foundation

/// Settings runs in its own process, so it reads the installed set from here and asks for changes.
extension RaycastExtensionManager {
    var settingsStatus: MainAppStatus.RaycastExtensions {
        var status = MainAppStatus.RaycastExtensions(
            catalogRevision: installed.hashValue, updates: updates.mapValues(\.title), updating: updating)
        status.appearances["speedtest"] = appearances.appearance(for: "speedtest")
        status.appearances["uuid-generator"] = appearances.appearance(for: "uuid-generator")
        for owner in installed {
            let name = owner.manifest.name
            status.appearances[name] = appearances.appearance(for: name)
            for command in owner.manifest.commands {
                var metadata = backgroundInfo(extension: name, command: command.name)
                metadata.menuBarSnapshot = nil
                let reference = RaycastExtensionCommandRef(extensionName: name, commandName: command.name)
                status.commands[reference.entryID] = metadata
            }
        }
        return status
    }

    /// Nothing installs, updates or scans while the feature is off, whatever Settings still shows.
    func perform(
        _ call: RaycastExtensionCall, settings: AppSettings,
        report: @escaping @MainActor @Sendable (RaycastExtensionCallEvent) -> Void
    ) async throws -> RaycastExtensionCallResult {
        var result = RaycastExtensionCallResult()
        guard isEnabled else {
            switch call {
            case .refresh, .checkForUpdates: return result
            default: throw RaycastExtensionLaunchError.turnedOff
            }
        }
        let onProgress: @Sendable (RaycastExtensionInstaller.Progress) -> Void = { progress in
            Task { @MainActor in report(.installing(progress)) }
        }
        switch call {
        case .refresh:
            await refresh()
        case .checkForUpdates:
            await checkForUpdates()
        case .installFolder(let folder):
            try await install(from: folder)
        case .importFromRaycast(let directories):
            let chosen = await Task.detached(priority: .userInitiated) {
                RaycastExtensionCatalog.importableFromRaycast().filter { directories.contains($0.directory) }
            }.value
            try Task.checkCancellation()
            result.failures = await importAllFromRaycast(chosen) { report(.imported($0)) }
        case .update(let names):
            // Unstructured, as closing Settings cancels its calls and these say they go on.
            result.failures = await Task { await update(names) }.value
        case .installListing(let listing):
            try await Task { try await install(listing, onProgress: onProgress) }.value
        case .installGitHub(let source):
            result.installedTitle = try await install(
                source, packageManager: settings.raycastExtensionPackageManager,
                additionalSearchPaths: settings.raycastExtensionSearchPaths, onProgress: onProgress
            ).title
        case .uninstall(let name):
            if let owner = extensionNamed(name) { await uninstall(owner) }
        }
        return result
    }
}
