import Foundation
import Testing

@testable import Bellpull

extension NotesSuite {
    /// Choosing a note for a chat. The example numbers are those of the chat content design.
    @MainActor
    @Suite("Note Picker", .timeLimit(.minutes(1)))
    struct NotePickerTests {
        private static func note(_ title: String) -> NoteSummary {
            NoteSummary(
                id: NoteID(rawValue: title + ".md"), title: title, firstLine: nil, modifiedAt: .distantPast)
        }

        /// Answers each search when told to, so the order they finish in is the test's.
        @MainActor
        private final class Notes {
            private(set) var asked: [String] = []
            var onFind: NotePickerSession.Find = { _ in .success([]) }
            var attached: [NoteID] = []
            let palette = PaletteState()
            private(set) lazy var session = NotePickerSession(debounce: .zero) { [unowned self] in
                asked.append($0)
                return await onFind($0)
            }
            var screen: NotePickerScreen {
                NotePickerScreen(session: session, vm: palette) { [unowned self] in attached.append($0) }
            }

            /// As the palette does on opening the screen and on each new query.
            func type(_ query: String) {
                palette.query = query
                session.search(query)
            }
        }

        @Test("E12: it opens on every note, and typing narrows them")
        func opensAndSearches() async throws {
            let notes = Notes()
            notes.onFind = {
                .success($0.isEmpty ? [Self.note("Plan"), Self.note("Notes")] : [Self.note("Notes")])
            }
            #expect(notes.screen.rows.isEmpty)
            notes.session.open()
            await notes.session.waitUntilSettled()
            #expect(notes.screen.rows.map(\.title) == ["Plan", "Notes"])
            notes.type("budget")
            await notes.session.waitUntilSettled()
            #expect(notes.screen.rows.map(\.title) == ["Notes"])
            #expect(notes.asked == ["", "budget"])
            notes.session.reset()
            #expect(notes.screen.rows.isEmpty)
        }

        @Test("E3, E17: ↵ attaches the selected note, and neither ⌘↵ nor ⇥ does anything")
        func activating() async throws {
            let notes = Notes()
            notes.onFind = { _ in .success([Self.note("Plan"), Self.note("Notes")]) }
            notes.session.open()
            await notes.session.waitUntilSettled()
            #expect(notes.screen.primaryActionTitle == "Attach to Chat")
            #expect(notes.screen.tab(at: 1, backwards: false))
            #expect(!notes.screen.secondary(at: 1))
            #expect(notes.attached.isEmpty)
            notes.screen.activate(at: 1)
            #expect(notes.attached == [NoteID(rawValue: "Notes.md")])
            notes.screen.activate(at: 2)
            #expect(notes.attached.count == 1)
        }

        @Test("R5: the rows of an older query stay up but cannot be attached")
        func staleRows() async throws {
            let notes = Notes()
            notes.onFind = { _ in .success([Self.note("Plan")]) }
            notes.session.open()
            await notes.session.waitUntilSettled()
            notes.type("budget")
            #expect(notes.screen.rows.count == 1)
            notes.screen.activate(at: 0)
            #expect(notes.attached.isEmpty)
            await notes.session.waitUntilSettled()
            notes.screen.activate(at: 0)
            #expect(notes.attached.count == 1)
        }

        @Test("R5: a slow answer to an older query never replaces a newer one")
        func slowAnswer() async throws {
            let notes = Notes()
            let (stream, slow) = AsyncStream<Void>.makeStream()
            notes.onFind = { query in
                if query == "a" { for await _ in stream { break } }
                return .success([Self.note(query)])
            }
            notes.type("a")
            for _ in 0..<1_000 where notes.asked.isEmpty { await Task.yield() }
            try #require(notes.asked == ["a"])
            notes.type("ab")
            await notes.session.waitUntilSettled()
            slow.yield()
            for _ in 0..<50 { await Task.yield() }
            #expect(notes.screen.rows.map(\.title) == ["ab"])
        }

        @Test("R7: a folder that cannot be read says so")
        func unreadableFolder() async throws {
            let notes = Notes()
            let failure = NotesRepository.Failure.invalidLocation(URL(filePath: "/gone"))
            notes.onFind = { _ in .failure(failure) }
            notes.session.open()
            await notes.session.waitUntilSettled()
            #expect(notes.session.failure == failure)
            #expect(notes.screen.rows.isEmpty)
        }
    }
}
