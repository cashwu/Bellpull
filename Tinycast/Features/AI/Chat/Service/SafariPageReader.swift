import AppKit

/// Asks Safari for the page in front. Closures, so a suite can stand in for Safari.
struct SafariPageReader: Sendable {
    /// Whether Tinycast may control Safari.
    enum Access: Sendable { case allowed, undecided, denied, notRunning, failed }

    struct Page: Equatable, Sendable {
        let title: String
        let url: String
        let text: String
    }

    enum Outcome: Equatable, Sendable {
        case page(Page)
        case noPage
        case denied
        case failed
    }

    /// `true` lets macOS ask, and returns once that is answered and the keyboard is back.
    var access: @Sendable (_ asking: Bool) async -> Access
    var page: @Sendable () async -> Outcome

    static let bundleID = "com.apple.Safari"
    static let live = Self(access: { await safariAccess(asking: $0) }, page: { await safariPage() })
}

extension SafariPageReader {
    /// The running check keeps `tell` from starting Safari. A window without tabs, such as its
    /// settings, is passed over, but one that quit or stopped answering ends the search.
    static let script = """
        if application id "\(bundleID)" is not running then return {}
        with timeout of 15 seconds
            tell application id "\(bundleID)"
                repeat with aWindow in windows
                    set aTab to missing value
                    try
                        set aTab to current tab of aWindow
                    on error message number code
                        if code is in {-1712, -600, -609} then error message number code
                    end try
                    if aTab is not missing value then
                        set answer to {name of aTab, URL of aTab, text of aTab}
                        repeat with part in answer
                            if contents of part is missing value then set contents of part to ""
                        end repeat
                        return answer
                    end if
                end repeat
            end tell
        end timeout
        return {}
        """

    static func outcome(of answer: NSAppleEventDescriptor, error: Int?) -> Outcome {
        switch error {
        case nil: break
        case errAEEventNotPermitted: return .denied
        // Safari quit after it was found running.
        case procNotFound, connectionInvalid: return .noPage
        default: return .failed
        }
        guard answer.numberOfItems == 3 else { return answer.numberOfItems == 0 ? .noPage : .failed }
        let parts = (1...3).map { answer.atIndex($0)?.stringValue ?? "" }
        return .page(Page(title: parts[0], url: parts[1], text: parts[2]))
    }

    @concurrent
    private static func safariAccess(asking: Bool) async -> Access {
        let safari = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        let status = AEDeterminePermissionToAutomateTarget(
            safari.aeDesc, typeWildCard, typeWildCard, asking)
        // Only after the answer does macOS give the keyboard back to the app under its question, which
        // would close Quick AI or the explanation if either opened before that.
        if asking { try? await Task.sleep(for: .milliseconds(500)) }
        switch Int(status) {
        case Int(noErr): return .allowed
        case errAEEventWouldRequireUserConsent: return .undecided
        case errAEEventNotPermitted: return .denied
        case procNotFound, connectionInvalid: return .notRunning
        default: return .failed
        }
    }

    @concurrent
    private static func safariPage() async -> Outcome {
        guard let script = NSAppleScript(source: script) else { return .failed }
        var error: NSDictionary?
        let answer = script.executeAndReturnError(&error)
        // An error without a number is still an error.
        return outcome(
            of: answer, error: error.map { $0[NSAppleScript.errorNumber] as? Int ?? Int(paramErr) })
    }
}
