import Testing

@testable import Bellpull

extension SettingsSuite {
    /// The host runs in English, so a table gives an on-screen name a stand-in "English original".
    /// Unless a test says otherwise, the target's own name, path and keywords don't match it, so
    /// finding it proves the lookup.
    @MainActor
    @Suite("English Search")
    struct SettingsEnglishSearchTests {
        private static let untranslated = EnglishInterfaceText(localized: [:], english: [:])

        /// E16: the pane's own settings match in English too, and still come after it.
        @Test func aPanesEnglishNameFindsThePaneFirst() {
            let english = Self.originals(["Notes": "Zorvex", "Enable Notes": "Enable Zorvex"])
            #expect(SettingsSearchCatalog.results(for: "zorvex", english: Self.untranslated).isEmpty)
            let first = SettingsSearchCatalog.results(for: "zorvex", english: english).first
            #expect(first?.tab == .notes)
            #expect(first?.anchor == nil)
        }

        /// E17
        @Test func englishPaneAndSettingNamesTogetherFindTheSetting() {
            let english = Self.originals(["General": "Zorvex", "Language": "Quijby"])
            #expect(SettingsSearchCatalog.results(for: "zorvex quijby", english: Self.untranslated).isEmpty)
            let titles = SettingsSearchCatalog.results(for: "zorvex quijby", english: english).map(\.title)
            #expect(titles.contains("Language"))
        }

        /// A path is a pane and a section, each with its own translation.
        @Test func englishPaneAndSectionNamesBothFindASetting() {
            let english = Self.originals(["General": "Zorvex", "Appearance": "Quijby"])
            #expect(SettingsSearchCatalog.results(for: "zorvex quijby", english: Self.untranslated).isEmpty)
            let titles = SettingsSearchCatalog.results(for: "zorvex quijby", english: english).map(\.title)
            #expect(titles.contains("Interface size"))
        }

        /// E18: "slots" is a keyword of Compact Shortcuts and of nothing about notes.
        @Test func anEnglishNameOutranksAKeyword() throws {
            let english = Self.originals(["Enable Notes": "Slots Enabled"])
            let titles = SettingsSearchCatalog.results(for: "slots", english: english).map(\.title)
            let named = try #require(titles.firstIndex(of: "Enable Notes"))
            let keyword = try #require(titles.firstIndex(of: "Compact Shortcuts"))
            #expect(named < keyword)
        }

        /// "Enable Notes" matches as shown, but its original matches better than "Notes commands".
        @Test func theBetterOfTheShownAndEnglishNamesRanksASetting() throws {
            func enableNotesLeads(_ english: EnglishInterfaceText) throws -> Bool {
                let titles = SettingsSearchCatalog.results(for: "notes", english: english).map(\.title)
                let enable = try #require(titles.firstIndex(of: "Enable Notes"))
                return try enable < #require(titles.firstIndex(of: "Notes commands"))
            }
            #expect(try !enableNotesLeads(Self.untranslated))
            #expect(try enableNotesLeads(Self.originals(["Enable Notes": "Notes"])))
        }

        /// E19
        @Test(arguments: ["notes", "general language", "clipboard", "window manage", "zzzz"])
        func anEnglishInterfaceSearchesOnlyTheShownText(_ query: String) {
            #expect(
                SettingsSearchCatalog.results(for: query)
                    == SettingsSearchCatalog.results(for: query, english: Self.untranslated))
        }

        /// E21
        @Test func aQueryMayMixTheShownTextWithEnglish() {
            let english = Self.originals(["Launch at login": "Zorvex"])
            #expect(SettingsSearchCatalog.results(for: "login zorvex", english: Self.untranslated).isEmpty)
            let first = SettingsSearchCatalog.results(for: "login zorvex", english: english).first
            #expect(first?.title == "Launch at login")
        }

        /// E22
        @Test func anUnknownWordFindsNothing() throws {
            let tables = try InterfaceTables()
            let english = Self.originals(["Notes": "Zorvex", "General": "Quijby"])
            #expect(SettingsSearchCatalog.results(for: "zzzz", english: tables.text).isEmpty)
            #expect(SettingsSearchCatalog.results(for: "zzzz", english: english).isEmpty)
        }

        /// E23: a setting listed only as its pane's keyword needs its English beside the translation.
        /// In this English host the two read the same, so both being there is what can be checked.
        @Test func theCompactModeWidgetsSettingCarriesItsEnglishName() throws {
            let pane = try #require(
                SettingsSearchCatalog.entries.first { $0.tab == .widgets && $0.anchor == nil })
            #expect(pane.keywords.filter { $0 == "Show Widgets in Compact Mode" }.count == 2)
            #expect(SettingsSearchCatalog.results(for: "show widgets").contains(pane))
        }

        @Test(arguments: [("", 0), (" \n", 0), ("notes", 1)])
        func onlyAMeaningfulQueryReadsTheTable(_ query: String, _ expected: Int) {
            var reads = 0
            func table() -> EnglishInterfaceText {
                reads += 1
                return Self.untranslated
            }
            _ = SettingsSearchCatalog.results(for: query, english: table())
            #expect(reads == expected)
        }

        @Test(arguments: SettingsTab.allCases)
        func everyPaneIsFoundInEnglishFromItsTranslation(_ tab: SettingsTab) throws {
            let tables = try InterfaceTables()
            let translations = tables.translations(ofEnglish: tab.title)
            #expect(!translations.isEmpty)
            for shown in translations where shown != tab.title {
                #expect(tables.text.titles(for: shown).contains(tab.title), "\(shown)")
            }
        }

        private static func originals(_ names: [String: String]) -> EnglishInterfaceText {
            EnglishInterfaceText(
                localized: Dictionary(uniqueKeysWithValues: names.keys.map { ($0, $0) }), english: names)
        }
    }
}
