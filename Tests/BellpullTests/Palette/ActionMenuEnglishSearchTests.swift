import Testing

@testable import Bellpull

extension PaletteSuite {
    /// Searches menus as the Traditional Chinese interface shows them, with the shipped tables.
    @Suite("Action Menu English Search")
    struct ActionMenuEnglishSearchTests {
        private let tables: InterfaceTables
        private let quicklinkMenu: [String]

        init() throws {
            let tables = try InterfaceTables()
            self.tables = tables
            quicklinkMenu = try [
                "Open Quicklink", "Add to Favorites", "Copy Deeplink", "Reset Ranking",
                "Hide from Root Search", "Copy Link", "Edit Quicklink"
            ].map { try tables.shown($0) }
        }

        /// E9
        @Test func englishFindsAndPreselectsTheTranslatedAction() throws {
            let result = search("edi", in: quicklinkMenu)
            let edit = try #require(result.titles.firstIndex(of: "編輯快速連結"))
            #expect(result.bestMatch == edit)
        }

        /// E10
        @Test func theShownTextStillFindsTheAction() {
            let result = search("編輯", in: quicklinkMenu)
            #expect(result.titles == ["編輯快速連結"])
            #expect(result.bestMatch == 0)
        }

        /// E11
        @Test func englishFindsOnlyTheActionsItNames() {
            #expect(search("copy", in: quicklinkMenu).titles == ["拷貝深層連結", "拷貝連結"])
        }

        /// E12
        @Test(arguments: ["paste", "finder"])
        func aTitleWithAnArgumentIsFoundByEitherPart(_ query: String) throws {
            let paste = try tables.shown("Paste to %@", "Finder")
            #expect(paste == "貼到 Finder")
            #expect(search(query, in: [paste, "maps"]).titles == [paste])
        }

        /// E13
        @Test(arguments: ["off", "close"])
        func everyEnglishOriginalFindsAnAmbiguousTitle(_ query: String) throws {
            let close = try tables.shown("Close")
            #expect(close == "關閉")
            #expect(search(query, in: [close, "maps"]).titles == [close])
        }

        /// E14
        @Test func aUsersOwnTitlesAreNotFoundByAnActionName() {
            #expect(search("edit", in: ["maps", "我的工作"]).titles.isEmpty)
        }

        /// E15
        @Test func anUnknownWordFindsNothing() {
            #expect(search("zzz", in: quicklinkMenu).titles.isEmpty)
        }

        /// E20
        @Test func aTranslatedArgumentIsFoundInEnglish() throws {
            let pin = try tables.shown("Pin %@", tables.shown("Emoji"))
            #expect(pin == "釘選 表情符號")
            #expect(search("pin emoji", in: [pin, "maps"]).titles == [pin])
        }

        @Test func theBetterOfTheShownAndEnglishScoresCounts() throws {
            let table = EnglishInterfaceText(localized: ["Paste Plain": "Plain"], english: [:])
            let shown = try #require(ActionMenuSearchQuery("plain", english: table).score("Plain"))
            let english = try #require(ActionMenuSearchQuery("paste plain", english: table).score("Plain"))
            #expect(shown == ActionMenuSearchQuery("plain").score("Plain"))
            #expect(english == ActionMenuSearchQuery("paste plain").score("Paste Plain"))
        }

        @Test(arguments: [("", 0), (" \n", 0), ("edi", 1)])
        func onlyAMeaningfulQueryReadsTheTable(_ query: String, _ expected: Int) {
            var reads = 0
            func table() -> EnglishInterfaceText {
                reads += 1
                return tables.text
            }
            _ = ActionMenuSearchQuery(query, english: table())
            #expect(reads == expected)
        }

        /// E19: the test host runs in English, so the default table changes nothing.
        @Test(arguments: ["paste", "ptxt", "finder", "zzz"])
        func anEnglishInterfaceScoresOnlyTheShownText(_ query: String) {
            for title in ["Paste to Finder", "Paste as Plain Text", "Close", "關閉", "貼到 Finder"] {
                #expect(
                    ActionMenuSearchQuery(query).score(title)
                        == FuzzyMatch.score(FuzzyMatch.Query(query), candidate: title))
            }
        }

        private func search(_ query: String, in titles: [String]) -> (titles: [String], bestMatch: Int?) {
            let menu = PopoverMenuContent(items: titles.map { PopoverMenuItem(title: $0, icon: .blank) })
            let result = menu.matching(ActionMenuSearchQuery(query, english: tables.text))
            return (result.content.items.map(\.title), result.bestMatch)
        }
    }
}
