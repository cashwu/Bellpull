import AppKit

@MainActor
protocol RestartableApplication {
    var bundleIdentifier: String? { get }
    var bundleURL: URL? { get }
    var activationPolicy: NSApplication.ActivationPolicy { get }
    var isTerminated: Bool { get }
    func terminate() -> Bool
}

extension NSRunningApplication: RestartableApplication {}

enum AppLauncher {

    @MainActor
    static func launch(_ url: URL, allowsRunningApplicationSubstitution: Bool = true) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.allowsRunningApplicationSubstitution = allowsRunningApplicationSubstitution
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    @MainActor
    static func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    @MainActor
    static func open(_ url: URL, in application: URL) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.allowsRunningApplicationSubstitution = false
        _ = try await NSWorkspace.shared.open(
            [url], withApplicationAt: application, configuration: configuration)
    }

    @MainActor
    static func showInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
        bringFileViewerForwardIfRefused()
    }

    /// While `.regular` and inactive, cooperative activation refuses the viewer's own activation.
    @MainActor
    private static func bringFileViewerForwardIfRefused() {
        guard NSApp.activationPolicy() == .regular, !NSApp.isActive,
            let viewer = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: fileViewerBundleID)
        else { return }
        NSWorkspace.shared.openApplication(at: viewer, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The global `NSFileViewer` default is how a replacement file viewer takes over reveals.
    private static var fileViewerBundleID: String {
        UserDefaults.standard.string(forKey: "NSFileViewer") ?? "com.apple.finder"
    }

    /// No AppKit route for Get Info, so this drives Finder over Apple events — seconds when cold.
    static func showInfoInFinder(_ url: URL) async -> Bool {
        let source = """
            tell application "Finder"
                activate
                open information window of (POSIX file "\(url.path)" as alias)
            end tell
            """
        return await Task.detached(priority: .userInitiated) {
            guard let script = NSAppleScript(source: source) else { return false }
            var errorInfo: NSDictionary?
            script.executeAndReturnError(&errorInfo)
            return errorInfo == nil
        }.value
    }

    @MainActor
    static func openSettingsPane(bundleID: String) {
        guard let url = URL(string: "x-apple.systempreferences:" + bundleID) else { return }
        NSWorkspace.shared.open(url)
    }

    /// Focus the app if it isn't frontmost, hide it if it is, launch it if it isn't running.
    @MainActor
    static func toggle(bundleID: String) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first
        if let running, running.isActive {
            running.hide()
            return
        }
        if let url = running?.bundleURL
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        {
            // Dock-click semantics; a bare `activate()` does none of it reliably.
            NSWorkspace.shared.openApplication(
                at: url, configuration: NSWorkspace.OpenConfiguration())
        } else if let running {
            // Running app whose bundle URL can't be resolved (moved or deleted since launch).
            running.unhide()
            running.activate()
        }
    }

    @MainActor
    @discardableResult
    static func quit(bundleID: String, url: URL? = nil, force: Bool = false) -> Bool {
        let running = runningApplications(bundleID: bundleID, at: url)
        for app in running {
            if force { app.forceTerminate() } else { app.terminate() }
        }
        return !running.isEmpty
    }

    /// Long enough for any app to exit, short enough not to relaunch under the user.
    private static let exitGrace = Duration.seconds(5)

    @MainActor
    static func restartFrontmost(
        _ app: (any RestartableApplication)?, grace: Duration = exitGrace,
        open: (URL, NSWorkspace.OpenConfiguration) -> Void = {
            NSWorkspace.shared.openApplication(at: $0, configuration: $1)
        }
    ) async {
        // A bundle lookup could quit other instances at the same path.
        guard let app, app.activationPolicy == .regular,
            let id = app.bundleIdentifier, !id.isEmpty, id != Bundle.main.bundleIdentifier,
            !quitAllExclusions.contains(id), let url = app.bundleURL, url.isFileURL,
            !app.isTerminated, !Task.isCancelled, app.terminate()
        else { return }
        let deadline = ContinuousClock.now + grace
        guard await waitForExit(of: [app], until: deadline),
            !Task.isCancelled, ContinuousClock.now < deadline
        else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        // Reusing a sibling at the same URL would leave the terminated instance unreplaced.
        configuration.createsNewApplicationInstance = true
        open(url, configuration)
    }

    /// A refused quit — a save sheet left standing — relaunches nothing.
    @MainActor
    static func restart(bundleID: String, url: URL) async {
        let target = url.resolvingSymlinksInPath().standardizedFileURL
        let running = runningApplications(bundleID: bundleID, at: target)
        guard !running.isEmpty, !Task.isCancelled, await quitAwaitingExit(running), !Task.isCancelled
        else { return }
        launch(target, allowsRunningApplicationSubstitution: false)
    }

    @MainActor
    static func quitAwaitingExit(bundleID: String, url: URL) async -> Bool {
        let running = runningApplications(bundleID: bundleID, at: url)
        return await quitAwaitingExit(running)
    }

    @MainActor
    private static func runningApplications(bundleID: String, at url: URL?) -> [NSRunningApplication] {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard let target = url?.resolvingSymlinksInPath().standardizedFileURL else { return running }
        return running.filter { $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL == target }
    }

    @MainActor
    private static func quitAwaitingExit(_ apps: [NSRunningApplication]) async -> Bool {
        guard !Task.isCancelled else { return false }
        for app in apps { app.terminate() }
        return await waitForExit(of: apps)
    }

    @MainActor
    private static func waitForExit(
        of apps: [any RestartableApplication], until deadline: ContinuousClock.Instant = .now + exitGrace
    ) async -> Bool {
        while apps.contains(where: { !$0.isTerminated }) {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { return false }
            do {
                try await Task.sleep(for: .milliseconds(50))
            } catch {
                return false
            }
        }
        return !Task.isCancelled
    }

    /// Finder is never a Quit All target: `terminate()` only makes it relaunch.
    private static let quitAllExclusions: Set<String> = ["com.apple.finder"]

    /// Every app with a Dock presence, bar Finder and us; resolved once, so it can't drift.
    @MainActor
    static func quitAllTargets() -> [NSRunningApplication] {
        // By bundle, not policy: a window flips us `.regular`, and Settings is a second process.
        let own = Bundle.main.bundleIdentifier
        return NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular
                && app.bundleIdentifier != own
                && !quitAllExclusions.contains(app.bundleIdentifier ?? "")
        }
    }
}
