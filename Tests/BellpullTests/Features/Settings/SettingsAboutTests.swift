import Testing

@testable import Bellpull

extension SettingsSuite {
    @MainActor
    @Suite("About")
    struct SettingsAboutTests {
        @Test func searchingVersionFindsAbout() {
            #expect(SettingsSearchCatalog.results(for: "version").contains { $0.tab == .about })
        }
    }
}
