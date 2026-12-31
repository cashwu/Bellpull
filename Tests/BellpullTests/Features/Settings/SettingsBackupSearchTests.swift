import Testing

@testable import Bellpull

extension SettingsSuite {
    @MainActor
    @Suite("Backup search")
    struct SettingsBackupSearchTests {
        @Test func searchingRestoreFindsBackup() {
            #expect(SettingsSearchCatalog.results(for: "restore").contains { $0.tab == .backup })
        }
    }
}
