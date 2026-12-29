import Foundation
import Testing

@testable import Tinycast

@Suite("Text replacement import", .timeLimit(.minutes(1)))
@MainActor
struct TextReplacementImportTests {
    // MARK: - Reading

    @Test("E1: a replacement becomes an enabled snippet named after its text")
    func aReplacementBecomesASnippet() {
        let snippets = TextReplacementImport.parse([Self.replacement("!addr", "台北市信義路 1 號")])
        #expect(
            snippets == [
                Snippet(name: "台北市信義路 1 號", text: "台北市信義路 1 號", keyword: "!addr")
            ])
    }

    @Test("E2: a blank shortcut, empty text and one switched off are left out")
    func unusableReplacementsAreLeftOut() {
        let snippets = TextReplacementImport.parse([
            Self.replacement("", "No shortcut"), Self.replacement(" \n", "Blank shortcut"),
            Self.replacement("!empty", ""), Self.replacement("!off", "Off", on: 0),
            ["replace": "!no-text"], ["with": "No shortcut key"], Self.replacement("!ok", "Kept")
        ])
        #expect(snippets.map(\.keyword) == ["!ok"])
    }

    @Test("E2: one that doesn't say whether it is on is kept")
    func aMissingSwitchCountsAsOn() {
        #expect(TextReplacementImport.parse([["replace": "!ok", "with": "Kept"]]).count == 1)
    }

    @Test("E3: the text is untouched, and its first line with anything on it is the name")
    func multilineTextIsKeptAsWritten() {
        let text = "\n  Dear Sam,\nThanks \n"
        let snippets = TextReplacementImport.parse([Self.replacement(" !dear ", text)])
        #expect(snippets == [Snippet(name: "Dear Sam,", text: text, keyword: "!dear")])
    }

    @Test(
        "E4: a long name is cut, and blank text is named after the keyword",
        arguments: [
            (String(repeating: "長", count: 40), String(repeating: "長", count: 40)),
            (String(repeating: "長", count: 41), String(repeating: "長", count: 40) + "…"),
            ("  ", "!key")
        ])
    func namesAreShortAndNeverBlank(_ text: String, _ name: String) {
        let snippets = TextReplacementImport.parse([Self.replacement("!key", text)])
        #expect(snippets == [Snippet(name: name, text: text, keyword: "!key")])
    }

    @Test func anythingButAListOfReplacementsIsNothing() {
        #expect(TextReplacementImport.parse(nil).isEmpty)
        #expect(TextReplacementImport.parse("text").isEmpty)
        #expect(TextReplacementImport.parse([1, 2]).isEmpty)
        #expect(TextReplacementImport.parse(["replace": "!a", "with": "A"]).isEmpty)
    }

    // MARK: - Importing

    @Test("E5: a keyword a snippet already has is skipped, whatever its case, even a disabled one's")
    func usedKeywordsAreSkipped() async throws {
        let library = try Library([("!sig", "Sam"), ("!new", "New")])
        let existing = try library.repository.create(
            Snippet(name: "Signature", text: "Mine", keyword: "!SIG", isEnabled: false))
        await library.store.start()

        let offer = try await library.importer.offer().get()
        #expect(offer.snippets.map(\.keyword) == ["!new"])
        #expect(offer.skipped == 1)
        #expect(await library.importer.add(offer) == nil)

        let records = try library.repository.load().records
        #expect(Set(records.map(\.snippet.keyword)) == ["!SIG", "!new"])
        #expect(records.map(\.snippet).contains(existing.snippet))
        #expect(library.store.snippets.count == 2)
        #expect(library.messages.all == ["Imported 1 snippet. Skipped 1 whose keyword is already in use."])
    }

    @Test("E6: of two replacements with the same shortcut, the first is imported")
    func sharedShortcutsImportOnce() async throws {
        let library = try Library([("omw", "On my way"), (" OMW ", "Shouting")])
        await library.store.start()
        let offer = try await library.importer.offer().get()
        #expect(offer.snippets.map(\.text) == ["On my way"])
        #expect(offer.skipped == 1)
    }

    @Test("E7: importing again adds nothing, even after an imported snippet was edited")
    func importingAgainAddsNothing() async throws {
        let library = try Library([("!a", "Alpha"), ("!b", "Beta")])
        await library.store.start()
        #expect(await library.importer.add(try await library.importer.offer().get()) == nil)
        #expect(library.messages.all == ["Imported 2 snippets."])
        var edited = try #require(library.store.snippets.first)
        edited.snippet.name = "Renamed"
        edited.snippet.text = "Rewritten"
        try await library.store.save(edited)

        let again = await library.importer.offer()
        #expect(throws: TextReplacementImporter.Problem.everyKeywordUsed) { try again.get() }
        #expect(try library.repository.load().records.count == 2)
    }

    @Test("E8: a keyword taken while the question was open is skipped too")
    func aKeywordTakenMeanwhileIsSkipped() async throws {
        let library = try Library([("!new", "New"), ("!other", "Other")])
        await library.store.start()
        let offer = try await library.importer.offer().get()
        #expect(offer.skipped == 0)
        // Straight to disk, as the main app writes while Settings asks.
        _ = try library.repository.create(Snippet(name: "Mine", text: "Mine", keyword: "!New"))

        #expect(await library.importer.add(offer) == nil)
        #expect(Set(try library.repository.load().records.map(\.snippet.text)) == ["Mine", "Other"])
        #expect(library.messages.all == ["Imported 1 snippet. Skipped 1 whose keyword is already in use."])
    }

    @Test("E8: with every keyword taken meanwhile, it says so")
    func everyKeywordTakenMeanwhileIsReported() async throws {
        let library = try Library([("!new", "New")])
        await library.store.start()
        let offer = try await library.importer.offer().get()
        _ = try library.repository.create(Snippet(name: "Mine", text: "Mine", keyword: "!new"))

        #expect(await library.importer.add(offer) == .everyKeywordUsed)
        #expect(library.messages.all.isEmpty)
    }

    @Test("E9: a Mac without text replacements has nothing to import")
    func noReplacementsIsReported() async throws {
        let library = try Library([])
        await library.store.start()
        let offer = await library.importer.offer()
        #expect(throws: TextReplacementImporter.Problem.noReplacements) { try offer.get() }
    }

    @Test("E9: one with every text replacement switched off has nothing to import either")
    func onlyUnusableReplacementsIsReported() async throws {
        let library = try Library([("!off", "Off")], on: 0)
        await library.store.start()
        let offer = await library.importer.offer()
        #expect(throws: TextReplacementImporter.Problem.noReplacements) { try offer.get() }
    }

    @Test("E10: a snippets folder that is gone is reported before anything is offered")
    func aMissingFolderIsReported() async throws {
        let library = try Library([("!new", "New")], createsParentFolders: false)
        await library.store.start()
        let folder = library.repository.snippetsDirectory
        try FileManager.default.removeItem(at: folder.deletingLastPathComponent())

        let offer = await library.importer.offer()
        let problem = #expect(throws: TextReplacementImporter.Problem.self) { try offer.get() }
        #expect(problem?.title == "Import Failed")
        #expect(problem?.message.contains(folder.path) == true)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test("E10: a folder that turns read-only before the import is reported, with nothing written")
    func aFailedWriteIsReported() async throws {
        let library = try Library([("!new", "New")])
        await library.store.start()
        let offer = try await library.importer.offer().get()
        let folder = library.repository.snippetsDirectory.path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }

        let problem = await library.importer.add(offer)
        #expect(problem?.title == "Import Failed")
        #expect(problem?.message.isEmpty == false)
        #expect(library.messages.all.isEmpty)
        #expect(try library.repository.load().records.isEmpty)
    }

    @Test("R9: a batch that fails halfway leaves none of its files")
    func aHalfWrittenBatchIsRemoved() throws {
        let library = try Library([])
        let batch = [
            Snippet(name: "First", text: "1", keyword: "!1"),
            Snippet(name: String(repeating: "x", count: 300), text: "2", keyword: "!2")
        ]
        #expect(throws: SnippetRepository.RepositoryError.self) {
            try library.repository.importSnippets(batch, skippingUsedKeywords: true)
        }
        #expect(try library.repository.load().records.isEmpty)
    }

    @Test("Other imports still keep both snippets that share a keyword")
    func otherImportsKeepSharedKeywords() throws {
        let library = try Library([])
        let batch = [
            Snippet(name: "First", text: "1", keyword: "!same"),
            Snippet(name: "Second", text: "2", keyword: "!same")
        ]
        #expect(try library.repository.importSnippets(batch).count == 2)
    }

    @Test(
        "R7: the question lists five names at most, then how many more",
        arguments: [(5, "1\n2\n3\n4\n5"), (7, "1\n2\n3\n4\n5\nand 2 more.")])
    func theQuestionListsTheFirstNames(_ count: Int, _ summary: String) {
        let snippets = (1...count).map { Snippet(name: "\($0)", text: "Text") }
        #expect(TextReplacementImporter.Offer(snippets: snippets, skipped: 0).summary == summary)
    }

    // MARK: - Settings

    @Test("E11: settings search finds the row")
    func settingsSearchFindsTheRow() {
        let titles = SettingsSearchCatalog.results(for: "text replacement").map(\.title)
        #expect(titles.contains(String(localized: "Import Text Replacements")))
    }

    // MARK: - Fixtures

    private static func replacement(_ shortcut: String, _ text: String, on: Int = 1) -> [String: Any] {
        ["on": on, "replace": shortcut, "with": text]
    }

    @MainActor
    private final class Messages {
        var all: [String] = []
    }

    /// A snippets folder of the test's own, with text replacements that aren't this Mac's.
    @MainActor
    private struct Library {
        let scratch: ScratchDirectory
        let repository: SnippetRepository
        let store: SnippetsStore
        let messages = Messages()
        let importer: TextReplacementImporter

        init(
            _ replacements: [(String, String)], on: Int = 1, createsParentFolders: Bool = true
        ) throws {
            scratch = try ScratchDirectory("text-replacements")
            let parent = scratch.url.appending(path: "Synced", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            repository = SnippetRepository(
                bundleIdentifier: "com.example.replacements", applicationSupportRoot: scratch.url,
                snippetsDirectory: parent.appending(path: "Snippets", directoryHint: .isDirectory),
                createsParentFolders: createsParentFolders)
            store = SnippetsStore(repository: repository)
            let messages = messages
            importer = TextReplacementImporter(
                store: store, showMessage: { message, _ in messages.all.append(message) },
                systemReplacements: { replacements.map { replacement($0.0, $0.1, on: on) } })
        }
    }
}
