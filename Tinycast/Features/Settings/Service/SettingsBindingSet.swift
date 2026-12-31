import Foundation

/// Every setting's binding, built once and shared by folder sync and iCloud Sync.
@MainActor
struct SettingsBindingSet {
    let bindings: [SettingsFileBinding]
    let commit: () -> [SettingsFileIssue]
    /// Kept to apply a waiting launcher record once its app is installed.
    let launcher: LauncherSettingsFile
}
