import Foundation

/// How far a requested close has come. An app may answer it with a question instead.
enum WindowCloseProgress: Equatable, Sendable {
    case open, asking, closed

    /// A sheet blocks its own window; a modal dialog blocks every window of the app.
    static func resolve(
        isListed: Bool, hasSheet: @autoclosure () -> Bool, hasModalDialog: @autoclosure () -> Bool
    ) -> Self {
        guard isListed else { return .closed }
        return hasSheet() || hasModalDialog() ? .asking : .open
    }
}
