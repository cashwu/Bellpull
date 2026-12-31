import Foundation

/// What iCloud Sync kept on this Mac. Temporary: `docs/migrations.md` says when this can go.
enum CloudSyncLeftovers {
    static func remove(from defaults: UserDefaults, applicationSupport: URL) {
        for key in ["iCloudSyncEnabled", "iCloudSyncDisabledCategories", "iCloudSyncOptedInCategories"] {
            defaults.removeObject(forKey: key)
        }
        try? FileManager.default.removeItem(
            at: applicationSupport.appending(path: "CloudSync", directoryHint: .isDirectory))
    }
}
