import Foundation

/// This channel's own link scheme: `bellpull`, or `bellpull-dev` for Debug. Set in the Xcode project.
enum AppURLScheme {
    static let current: String = {
        guard let scheme = Bundle.main.object(forInfoDictionaryKey: "BellpullURLScheme") as? String
        else { preconditionFailure("Info.plist must name BellpullURLScheme") }
        return scheme
    }()
}
