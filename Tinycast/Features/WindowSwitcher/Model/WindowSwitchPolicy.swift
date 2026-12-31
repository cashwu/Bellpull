import Foundation

/// Which windows a switch offers, pure so the rule is testable without Accessibility.
enum WindowSwitchPolicy {
    /// A minimized window, or a hidden app's, can read as `AXDialog`; the minimize button
    /// keeps sheets out.
    static func isSwitchable(
        isStandardWindow: Bool, isMinimized: Bool, isAppHidden: Bool,
        canMinimize: @autoclosure () -> Bool
    ) -> Bool {
        isStandardWindow || ((isMinimized || isAppHidden) && canMinimize())
    }
}
