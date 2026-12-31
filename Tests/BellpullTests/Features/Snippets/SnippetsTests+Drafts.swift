import Foundation
import Testing

@testable import Tinycast

extension SnippetsTests {
    @Test("E12: one save writes once and reports the form it started from", .timeLimit(.minutes(1)))
    func aSaveOutlivesItsForm() async throws {
        let gate = AsyncStream<Void>.makeStream()
        var writes: [Snippet] = []
        var saved: [ObjectIdentifier] = []
        let runner = SnippetSaveRunner(
            write: { _, snippet in
                writes.append(snippet)
                for await _ in gate.stream {}
            },
            onSaved: { saved.append(ObjectIdentifier($0)) })
        let session = SnippetEditorSession(name: "Greeting", text: "你好", keyword: "")

        let save = try #require(runner.save(session))
        #expect(session.isSaving)
        #expect(runner.save(session) == nil)
        gate.continuation.finish()
        await save.value

        #expect(writes == [Snippet(name: "Greeting", text: "你好")])
        #expect(saved == [ObjectIdentifier(session)])
        #expect(!session.isSaving)
    }

    @Test("E12, E31: a failed save says why and waits to be asked again", .timeLimit(.minutes(1)))
    func aFailedSaveStaysOnItsForm() async throws {
        struct DiskFull: LocalizedError { var errorDescription: String? { "Disk full" } }
        var attempts = 0
        var saved = 0
        let runner = SnippetSaveRunner(
            write: { _, _ in
                attempts += 1
                if attempts == 1 { throw DiskFull() }
            },
            onSaved: { _ in saved += 1 })
        let session = SnippetEditorSession(name: "Greeting", text: "你好", keyword: "")

        await runner.save(session)?.value
        #expect(session.errorMessage == "Disk full")
        #expect(!session.isModified)
        #expect(session.isDraft)
        #expect((attempts, saved) == (1, 0))

        await runner.save(session)?.value
        #expect((attempts, saved) == (2, 1))
        #expect(session.errorMessage == nil)
    }

    @Test("E14: an outside edit blocks the draft, and its text survives")
    func anOutsideEditBlocksTheDraft() throws {
        let library = try DraftLibrary()
        let session = SnippetEditorSession(record: library.original)
        session.text = "Draft"
        let outside = try library.repository.save(
            Snippet(name: "Hello", text: "Outside"), fileURL: library.original.fileURL,
            expectedRevision: library.original.sourceRevision)

        session.noteSaved(outside)
        #expect(session.changeNotice != nil)
        #expect(throws: SnippetRepository.RepositoryError.self) { try library.save(session) }
        #expect(try library.repository.load().records.map(\.snippet.text) == ["Outside"])
    }

    @Test("E14: a pin alone neither warns nor blocks, and is kept")
    func aPinKeepsTheDraftSavable() throws {
        let library = try DraftLibrary()
        let session = SnippetEditorSession(record: library.original)
        session.text = "Draft"
        var pinned = library.original.snippet
        pinned.isPinned = true
        let current = try library.repository.save(
            pinned, fileURL: library.original.fileURL, expectedRevision: library.original.sourceRevision)

        session.noteSaved(current)
        #expect(session.changeNotice == nil)
        #expect(session.isModified)
        let saved = try library.save(session)
        #expect(saved.snippet.text == "Draft")
        #expect(saved.snippet.isPinned)
    }

    private struct DraftLibrary {
        private let scratch: ScratchDirectory
        let repository: SnippetRepository
        let original: StoredSnippet

        init() throws {
            scratch = try ScratchDirectory("snippet-drafts")
            repository = SnippetRepository(
                bundleIdentifier: "com.example.drafts", applicationSupportRoot: scratch.url)
            original = try repository.create(Snippet(name: "Hello", text: "Saved"))
        }

        @MainActor
        func save(_ session: SnippetEditorSession) throws -> StoredSnippet {
            let record = try #require(session.record)
            return try repository.save(
                session.snippet, fileURL: record.fileURL, expectedRevision: record.sourceRevision)
        }
    }
}
