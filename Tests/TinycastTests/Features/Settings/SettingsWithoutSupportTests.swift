import Foundation
import Testing

@testable import Tinycast

extension SettingsSuite {
    @MainActor
    @Suite("Without support and contact links")
    struct SettingsWithoutSupportTests {
        /// This fork hides About's links and support card, so no result may land on them.
        @Test(arguments: ["Support", "Links", "donate", "sponsor", "website", "issues"])
        func searchNeverOffersTheHiddenAboutSections(_ query: String) {
            let results = SettingsSearchCatalog.results(for: query)
            #expect(!results.contains { $0.anchor == .aboutLinks })
        }

        @Test func searchingVersionStillFindsAbout() {
            #expect(SettingsSearchCatalog.results(for: "version").contains { $0.tab == .about })
        }

        /// Hiding the command also stops its shortcut and deep link.
        @Test func theLauncherNeverOffersTheSupportCommand() throws {
            let scratch = try ScratchDirectory("without-support")
            let preferences = try ScratchDefaults("without-support")
            let index = AppIndex(
                ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
                aliases: AliasStore(defaults: preferences.defaults))
            #expect(!index.isCommandEnabled(.support))
            #expect(index.isCommandEnabled(.about))
        }
    }
}
