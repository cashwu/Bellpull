import FileIndexing
import Foundation
import Testing

@testable import Tinycast

extension PlatformSuite {
    @Suite("English Interface Text")
    struct EnglishInterfaceTextTests {
        @Test func everyEnglishOriginalOfAnAmbiguousTranslationIsReturnedOnce() {
            let text = EnglishInterfaceText(
                localized: ["Close": "關閉", "Turn Off": "關閉", "state-off": "關閉", "Off": "關閉"],
                english: ["state-off": "Off"])
            #expect(text.titles(for: "關閉").sorted() == ["Close", "Off", "Turn Off"])
        }

        @Test func aTranslationIdenticalToItsEnglishHasNoOtherOriginal() {
            let text = EnglishInterfaceText(localized: ["Finder": "Finder"], english: [:])
            #expect(text.titles(for: "Finder").isEmpty)
        }

        @Test func anArgumentIsTranslatedOnlyWhenItIsAnInterfaceText() {
            let text = EnglishInterfaceText(
                localized: ["Pin %@": "釘選 %@", "Emoji": "表情符號", "Finder": "Finder"], english: [:])
            #expect(text.titles(for: "釘選 表情符號") == ["Pin Emoji"])
            #expect(text.titles(for: "釘選 Finder") == ["Pin Finder"])
            #expect(text.titles(for: "釘選 我的工作") == ["Pin 我的工作"])
        }

        /// The argument can sit at the start, in the middle or at the end of either language.
        @Test func anArgumentIsFoundWhereverTheTranslationPutsIt() {
            let text = EnglishInterfaceText(
                localized: ["Allow %@": "%@ 允許", "Open %@ now": "用 %@ 打開"], english: [:])
            #expect(text.titles(for: "maps 允許") == ["Allow maps"])
            #expect(text.titles(for: "用 maps 打開") == ["Open maps now"])
        }

        @Test func aTranslationWithNothingInItsArgumentIsNotAMatch() {
            let text = EnglishInterfaceText(
                localized: ["Pin %@": "釘選 %@", "Say %@": "啊哈%@哈啊"], english: [:])
            #expect(text.titles(for: "釘選 ").isEmpty)
            // The fixed parts may not share characters of a shorter title.
            #expect(text.titles(for: "啊哈啊").isEmpty)
        }

        @Test func anExactTranslationStopsTheSearchForOnesWithArguments() {
            let text = EnglishInterfaceText(
                localized: ["Edit %@": "編輯 %@", "Edit Work Item": "編輯 工作"], english: [:])
            #expect(text.titles(for: "編輯 工作") == ["Edit Work Item"])
        }

        /// Too little fixed text, a second argument, or an argument that is not text.
        @Test(arguments: [
            ("in %@", "%@後", "下班後"), ("Every %@.", "每 %@。", "每 天。"), ("Copied %@%@", "已拷貝 %@%@", "已拷貝 甲乙"),
            ("%lld items", "%lld 個項目", "3 個項目"), ("%@ of %lld", "%2$lld 之中的 %1$@", "3 之中的 1")
        ])
        func aTranslationThatIsNotOneTextArgumentIsNotReversed(
            _ key: String, _ value: String, _ shown: String
        ) {
            #expect(EnglishInterfaceText(localized: [key: value], english: [:]).titles(for: shown).isEmpty)
        }

        @Test func anEscapedPercentSignIsNotAnArgument() {
            let text = EnglishInterfaceText(localized: ["Set %@ to 50%%": "將 %@ 設為 50%%"], english: [:])
            #expect(text.titles(for: "將 maps 設為 50%") == ["Set maps to 50%"])
        }

        /// E19: the test host runs in English, where there is nothing to look up.
        @Test(arguments: ["Close", "關閉", "Paste to Finder", "貼到 Finder"])
        func anEnglishInterfaceHasNoOriginals(_ shown: String) {
            #expect(EnglishInterfaceText.current.titles(for: shown).isEmpty)
        }

        // MARK: The shipped translations

        @Test func shippedTitlesWithArgumentsReturnOnlyTheirOwnEnglish() throws {
            let tables = try InterfaceTables()
            #expect(try tables.text.titles(for: tables.shown("Paste to %@", "Finder")) == ["Paste to Finder"])
            #expect(
                try tables.text.titles(for: tables.shown("Pin %@", tables.shown("Emoji"))) == ["Pin Emoji"])
        }

        @Test(arguments: ["maps", "我的工作", "下班後", "", "text.book.closed"])
        func aUsersOwnTitleHasNoOriginal(_ title: String) throws {
            #expect(try InterfaceTables().text.titles(for: title).isEmpty)
        }

        @Test func everyFilterNameIsFoundFromItsTranslation() throws {
            let tables = try InterfaceTables()
            let names =
                ClipboardFilter.allCases.map(\.title) + FileSearchFilter.allCases.map(\.title)
                + EmojiCategoryFilter.allCases.map(\.title) + DictionaryScope.allCases.map(\.title)
            for name in names {
                let translations = tables.translations(ofEnglish: name)
                #expect(!translations.isEmpty, "\(name) has no translation")
                for shown in translations where shown != name {
                    #expect(tables.text.titles(for: shown).contains(name), "\(shown)")
                }
            }
        }

        @Test(arguments: AppEntry.Kind.allCases)
        func everyPrimaryActionIsFoundFromItsTranslation(_ kind: AppEntry.Kind) throws {
            let tables = try InterfaceTables()
            let verb = kind.descriptor.openVerb
            #expect(
                try tables.text.titles(for: tables.shown(verb.key)).contains(verb.resolved()))
        }
    }
}
