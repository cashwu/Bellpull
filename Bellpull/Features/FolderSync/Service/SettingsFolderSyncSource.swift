import Foundation
import OSLog

/// The settings of `SettingsFileKey`, one item per key, in the settings format. Hotkeys, aliases and
/// hidden items are left to their own sources, which merge them one by one.
@MainActor
final class SettingsFolderSyncSource: FolderSyncSource {
    private static let logger = Logger(subsystem: "com.bellpull", category: "FolderSync")

    let id = FolderSyncSourceID.settings
    let isAlwaysSet = true
    /// In the file's order, so a change to several settings always applies in the same one.
    private let bindings: [SettingsFileBinding]
    private let keys: Set<String>

    init(bindings: [SettingsFileBinding]) {
        self.bindings = bindings
        keys = Set(bindings.map(\.key.rawValue))
    }

    func observe() {
        for binding in bindings { _ = binding.read() }
    }

    func snapshot() async -> [String: Data]? {
        Dictionary(
            uniqueKeysWithValues: bindings.map { binding in
                (binding.key.rawValue, SettingsFileFormat.render([binding.key: binding.read()]))
            })
    }

    func canHold(_ key: String) -> Bool { keys.contains(key) }

    func apply(_ winners: [FolderSyncItem], pending: Set<String>) async -> Set<String> {
        let payloads = Dictionary(
            uniqueKeysWithValues: winners.filter { pending.contains($0.key) }.map { ($0.key, $0.payload) })
        var issues: [SettingsFileIssue] = []
        for binding in bindings {
            guard let payload = payloads[binding.key.rawValue] ?? nil else { continue }
            guard let value = SettingsFileFormat.parse(payload)?[binding.key] else {
                issues.append(.invalidValue(binding.key))
                continue
            }
            issues += binding.write(value)
        }
        if let summary = SettingsFileIssue.summary(issues) {
            Self.logger.notice("Synced settings kept this Mac's value: \(summary, privacy: .public)")
        }
        return []
    }
}
