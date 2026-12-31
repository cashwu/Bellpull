import AppKit
@preconcurrency import ApplicationServices

/// Reads every switchable window over AX, once, and which apps have none. Shallow enough to stay
/// synchronous: unlike the menu walk it visits apps and their windows, never a tree.
@MainActor
enum WindowSwitchSweep {
    /// A sweep walks every app, so one hung process must not cost the full messaging timeout.
    private static let sweepTimeout: Float = 0.2

    /// Live AX handles for one window. Never `Sendable`: these do not leave the main actor.
    struct Element {
        let app: NSRunningApplication
        let application: AXUIElement
        /// The application itself on a windowless row, which offers nothing that reads a window.
        let window: AXUIElement
    }

    struct Snapshot {
        var entries: [WindowSwitchEntry]
        var elements: [Int: Element]
    }

    /// The switchable windows of one app that answered.
    struct AppWindows {
        struct Window {
            let element: AXUIElement
            let title: String
            let isMinimized: Bool
        }

        let application: AXUIElement
        let windows: [Window]
        /// A window did not answer, so an empty list does not prove the app has none.
        var isUnresponsive = false
    }

    /// `read` is nil for an app that can't be controlled or did not answer.
    static func snapshot(
        of apps: [NSRunningApplication] = WindowInventory.candidates(), ranks: [pid_t: Int],
        read: @MainActor (NSRunningApplication) -> AppWindows? = readWindows
    ) -> Snapshot {
        var entries: [WindowSwitchEntry] = []
        var elements: [Int: Element] = [:]

        for app in apps {
            guard let bundleID = app.bundleIdentifier, let reading = read(app) else { continue }
            let iconURL = app.bundleURL
            let iconStamp = iconURL.map(FileIconStamp.value(for:)) ?? 0
            func add(_ window: AXUIElement, title: String, isMinimized: Bool, isWindowless: Bool) {
                let handle = entries.count
                entries.append(
                    WindowSwitchEntry(
                        handle: handle, appName: app.localizedName ?? bundleID,
                        bundleID: bundleID, iconURL: iconURL, iconStamp: iconStamp,
                        title: title, isMinimized: isMinimized,
                        appRank: ranks[app.processIdentifier] ?? .max, isWindowless: isWindowless))
                elements[handle] = Element(app: app, application: reading.application, window: window)
            }
            for window in reading.windows {
                add(
                    window.element, title: window.title, isMinimized: window.isMinimized,
                    isWindowless: false)
            }
            if reading.windows.isEmpty, !reading.isUnresponsive {
                add(reading.application, title: "", isMinimized: false, isWindowless: true)
            }
        }
        return Snapshot(entries: entries, elements: elements)
    }

    private static func readWindows(of app: NSRunningApplication) -> AppWindows? {
        let application = AXWindowAccess.application(
            for: app.processIdentifier, timeout: sweepTimeout)
        guard Permissions.canControl(app),
            let reported = try? AXWindowAccess.reportedWindows(of: application, app: app)
        else { return nil }
        let isAppHidden = app.isHidden
        var isUnresponsive = false
        let windows = reported.compactMap { window -> AppWindows.Window? in
            AXUIElementSetMessagingTimeout(window, sweepTimeout)
            let subrole = AXWindowAccess.subrole(of: window)
            if !subrole.isAnswered { isUnresponsive = true }
            let minimized = AXWindowAccess.bool(window, kAXMinimizedAttribute) == true
            guard isSwitchable(
                window, subrole: subrole.value, minimized: minimized, isAppHidden: isAppHidden)
            else { return nil }
            return .init(
                element: window, title: AXWindowAccess.string(window, kAXTitleAttribute) ?? "",
                isMinimized: minimized)
        }
        return AppWindows(
            application: application, windows: windows, isUnresponsive: isUnresponsive)
    }

    /// Looser than the layout inventory's rule: a minimized window is exactly what a switcher is
    /// for, and a window on another Space reports no frame until it is raised.
    private static func isSwitchable(
        _ window: AXUIElement, subrole: String?, minimized: Bool, isAppHidden: Bool
    ) -> Bool {
        WindowSwitchPolicy.isSwitchable(
            isStandardWindow: subrole == (kAXStandardWindowSubrole as String),
            isMinimized: minimized, isAppHidden: isAppHidden,
            canMinimize: AXWindowAccess.element(window, kAXMinimizeButtonAttribute) != nil)
    }
}
