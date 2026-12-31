import AppKit
@preconcurrency import ApplicationServices

/// What the switcher asks of one window, injected so tests never touch a real app.
@MainActor
struct WindowSwitchControls {
    typealias Element = WindowSwitchSweep.Element

    /// False when there is no enabled close button, or the press failed.
    var pressClose: @MainActor (Element) -> Bool
    var closeProgress: @MainActor (Element) -> WindowCloseProgress
    /// Nil when the window does not answer.
    var isFullScreen: @MainActor (Element) -> Bool?
    /// False when nothing could be asked: no fullscreen support, no answer, or a failed press.
    /// True promises nothing, so read the state back.
    var requestFullScreen: @MainActor (Element, Bool) -> Bool
    var raise: @MainActor (Element, _ isMinimized: Bool) -> Void = raiseWindow
    var reopen: @MainActor (Element) -> Void = reopenApp

    func bringForward(_ element: Element, for entry: WindowSwitchEntry) {
        if entry.isWindowless { reopen(element) } else { raise(element, entry.isMinimized) }
    }

    static let live = Self(
        pressClose: pressCloseButton, closeProgress: progress,
        isFullScreen: { AXWindowAccess.fullScreenState($0.window) }, requestFullScreen: setFullScreen)

    /// Set on every element read here: none inherits it, and a hung app must not stall the palette.
    private static let timeout: Float = 0.2

    private static func raiseWindow(_ element: Element, isMinimized: Bool) {
        if isMinimized { _ = AXWindowAccess.unminimize(element.window) }
        AXWindowAccess.focus(element.window, in: element.application, of: element.app)
    }

    /// What a Dock click does: an app that hid its window shows it on the reopen event, where
    /// activating alone may not.
    private static func reopenApp(_ element: Element) {
        let app = element.app
        guard let url = app.bundleURL else {
            app.activate()
            return
        }
        // Unowned on purpose: the palette is already gone, and a sent reopen can't be taken back.
        Task {
            do {
                _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
            } catch {
                // The bundle may have moved since launch, though the app still runs.
                app.activate()
            }
        }
    }

    private static func pressCloseButton(_ element: Element) -> Bool {
        guard let button = AXWindowAccess.element(element.window, kAXCloseButtonAttribute) else {
            return false
        }
        AXUIElementSetMessagingTimeout(button, timeout)
        guard AXWindowAccess.bool(button, kAXEnabledAttribute) != false else { return false }
        // An app that asks from inside the press answers late, though the press did land.
        let result = AXUIElementPerformAction(button, kAXPressAction as CFString)
        return result == .success || result == .cannotComplete
    }

    /// An app that hides a closed window instead of destroying it still drops it from this list.
    private static func progress(_ element: Element) -> WindowCloseProgress {
        guard !element.app.isTerminated else { return .closed }
        guard let windows = try? AXWindowAccess.windows(in: element.application) else { return .open }
        return .resolve(
            isListed: windows.contains { CFEqual($0, element.window) },
            hasSheet: hasSheet(element.window),
            hasModalDialog: windows.contains {
                AXUIElementSetMessagingTimeout($0, timeout)
                return !CFEqual($0, element.window)
                    && AXWindowAccess.bool($0, kAXModalAttribute) == true
            })
    }

    private static func hasSheet(_ window: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(window, kAXChildrenAttribute as CFString, &value) == .success,
            let children = value as? [AXUIElement]
        else { return false }
        return children.contains {
            AXUIElementSetMessagingTimeout($0, timeout)
            return AXWindowAccess.string($0, kAXRoleAttribute) == (kAXSheetRole as String)
        }
    }

    /// The sequence `WindowMover` uses: `AXFullScreen`, then the green button.
    private static func setFullScreen(_ element: Element, _ wanted: Bool) -> Bool {
        let window = element.window
        if AXWindowAccess.isSettable(AXWindowAccess.fullScreenAttribute as String, on: window) {
            AXUIElementSetAttributeValue(
                window, AXWindowAccess.fullScreenAttribute, wanted ? kCFBooleanTrue : kCFBooleanFalse)
            // A failed write may still flip the window, so the button could flip it back.
            return true
        }
        guard
            let button = AXWindowAccess.element(
                window, AXWindowAccess.fullScreenButtonAttribute as String)
        else { return false }
        AXUIElementSetMessagingTimeout(button, timeout)
        let result = AXUIElementPerformAction(button, kAXPressAction as CFString)
        return result == .success || result == .cannotComplete
    }
}
