import Foundation

/// Something in synced settings Tinycast could not use, as the log says it.
enum SettingsFileIssue: Error, Equatable, Sendable {
    /// `JSONSerialization`'s own account, which names the line and column.
    case invalidJSON(String)
    /// The path whose value had to be an object; nil is the whole text.
    case notAnObject(String?)
    case unknownSetting(String)
    case invalidValue(SettingsFileKey)
    case invalidEntry(SettingsFileKey, String)

    var message: String {
        switch self {
        case .invalidJSON(let detail): String(localized: "not valid JSON — \(detail)")
        case .notAnObject(nil): String(localized: "the file must hold one JSON object")
        case .notAnObject(let path?): String(localized: "“\(path)” must be an object")
        case .unknownSetting(let path): String(localized: "unknown setting “\(path)”")
        case .invalidValue(let key): String(localized: "“\(key.rawValue)” has a value Tinycast can't use")
        case .invalidEntry(let key, let detail): "“\(key.rawValue)”: \(detail)"
        }
    }

    static func summary(_ issues: [SettingsFileIssue]) -> String? {
        guard let first = issues.first else { return nil }
        guard issues.count > 1 else { return first.message }
        return "\(first.message) (+\(issues.count - 1) more)"
    }
}
