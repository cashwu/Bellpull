import AppKit

@MainActor
final class RaycastExtensionMenuBarHost: RaycastExtensionHostContext {
    let owner: InstalledRaycastExtension
    let storage: RaycastExtensionStorage
    private let reference: RaycastExtensionCommandRef
    private var isInteractive: Bool
    private weak var manager: RaycastExtensionManager?
    private weak var coordinator: RaycastExtensionCoordinator?

    init(
        owner: InstalledRaycastExtension, command: RaycastExtensionCommand, launchType: RaycastExtensionLaunchType,
        storage: RaycastExtensionStorage,
        manager: RaycastExtensionManager, coordinator: RaycastExtensionCoordinator
    ) {
        self.owner = owner
        reference = RaycastExtensionCommandRef(extensionName: owner.manifest.name, commandName: command.name)
        isInteractive = launchType == .userInitiated
        self.storage = storage
        self.manager = manager
        self.coordinator = coordinator
    }

    var activeExtensionName: String? { owner.manifest.name }
    var activeLaunchType: RaycastExtensionLaunchType { isInteractive ? .userInitiated : .background }
    var targetApp: NSRunningApplication? { NSWorkspace.shared.frontmostApplication }
    var applicationURLs: [URL] { coordinator?.applicationURLs ?? [] }

    func enableInteraction() { isInteractive = true }
    func dismissForPaste() -> InjectionTarget? { InjectionTarget.current() }
    func closeMainWindow(clearRootSearch: Bool) {}
    func reopenPalette() { coordinator?.reopenPalette(hasRunningCommand: false) }
    func popToRoot() {}
    func clearSearchBar() {}
    func openPreferences(scope: String) { coordinator?.showExtensionSettings(for: owner) }
    func updateCommandMetadata(subtitle: String?) {
        manager?.updateCommandMetadata(subtitle: subtitle, for: reference)
    }
    func present(toast: RaycastExtensionToast) -> Int { 0 }
    func update(toast id: Int, with toast: RaycastExtensionToast) {}
    func hide(toast id: Int) {}

    func showHUD(_ text: String) {
        if isInteractive { coordinator?.showHUD(text) }
    }

    func confirmAlert(_ alert: RaycastExtensionAlert) async -> Bool {
        guard isInteractive else { return false }
        return await coordinator?.confirmExtensionAlert(alert) ?? false
    }

    func openWithPicker(path: String) async { await manager?.openWithPicker(path: path) }

    func launch(
        command: String, extensionName: String?, arguments: [String: String],
        fallbackText: String?, launchType: RaycastExtensionLaunchType, launchContext: [String: RaycastRenderValue]
    ) throws {
        try manager?.launch(
            command: command, extensionName: extensionName ?? owner.manifest.name,
            arguments: arguments, fallbackText: fallbackText, launchType: launchType,
            launchContext: launchContext)
    }

    func launch(_ link: RaycastExtensionDeepLink) throws { try manager?.launch(link) }
}
