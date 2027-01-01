import AppKit

/// Screen Recording permission. macOS reports "never asked" as denied, so having asked is remembered.
@MainActor
struct ScreenCaptureAccess {
    enum Status { case notAsked, granted, denied }

    /// Shared with the Settings process. Not in backups: another Mac has not been asked.
    static let askedKey = "screenRecordingAsked"
    static let live = Self(
        defaults: .standard, isGranted: { CGPreflightScreenCaptureAccess() },
        request: { _ = CGRequestScreenCaptureAccess() })

    let defaults: UserDefaults
    /// A round trip of some 20 ms to macOS.
    let isGranted: @Sendable () -> Bool
    let request: () -> Void

    var status: Status { status(isGranted: isGranted()) }

    /// For a pane that keeps asking while it is open.
    func statusOffMain() async -> Status {
        status(isGranted: await Task.detached { [isGranted] in isGranted() }.value)
    }

    private func status(isGranted: Bool) -> Status {
        if isGranted { return .granted }
        return defaults.bool(forKey: Self.askedKey) ? .denied : .notAsked
    }

    /// Returns before macOS has its answer.
    func ask() {
        defaults.set(true, forKey: Self.askedKey)
        request()
    }

    func openSettings() {
        // After Migration Assistant or a permission reset the flag outlives macOS's own record, and only
        // asking puts Bellpull back in the list.
        request()
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }
}
