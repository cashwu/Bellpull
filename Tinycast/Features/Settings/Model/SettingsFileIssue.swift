import Foundation

/// Something in synced settings Tinycast could not use, as the log says it.
enum SettingsFileIssue: Equatable, Sendable {
    case invalidValue(SettingsFileKey)
    case invalidEntry(SettingsFileKey, String)

    var message: String {
        switch self {
        case .invalidValue(let key): String(localized: "“\(key.rawValue)” has a value Bellpull can't use")
        case .invalidEntry(let key, let detail): "“\(key.rawValue)”: \(detail)"
        }
    }

    static func summary(_ issues: [SettingsFileIssue]) -> String? {
        guard let first = issues.first else { return nil }
        guard issues.count > 1 else { return first.message }
        return "\(first.message) (+\(issues.count - 1) more)"
    }
}
