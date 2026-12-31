import Foundation
import Testing
@testable import Bellpull

extension NotesSuite {
    /// Today's note, opened or created by one command. The example numbers are the design's.
    @MainActor
    @Suite("Daily Note")
    struct DailyNoteTests {
        private static let title = "2026-12-30"
        private static let id = NoteID(rawValue: "2026-12-30.md")

        @Test(
            "E1: the title is the Mac's own day",
            arguments: [("Asia/Taipei", "2026-12-31"), ("America/New_York", "2026-12-30")])
        func theTitleFollowsTheTimeZone(_ zone: String, _ expected: String) throws {
            let zone = try #require(TimeZone(identifier: zone))
            // 2026-12-30 16:30 UTC.
            #expect(DailyNote.title(on: Date(timeIntervalSince1970: 1_798_648_200), in: zone) == expected)
        }

        @Test("E2: with no note for today, an empty one is created and opened")
        func createsTheMissingNote() async throws {
            let session = try Session()
            #expect(await session.store.openNote(titled: Self.title))
            #expect(session.store.activeID == Self.id)
            #expect(session.store.activeTitle == Self.title)
            #expect(session.store.summaries.map(\.id) == [Self.id])
            #expect(try session.files() == ["2026-12-30.md": ""])
        }

        @Test("E3: a note already there is opened as it is, however often")
        func opensTheExistingNote() async throws {
            let session = try Session(["2026-12-30.md": "from the other Mac", "Other.md": "other"])
            for _ in 1...2 {
                #expect(await session.store.openNote(titled: Self.title))
                #expect(session.store.activeID == Self.id)
                #expect(session.store.source == "from the other Mac")
            }
            #expect(try session.files() == ["2026-12-30.md": "from the other Mac", "Other.md": "other"])
        }

        @Test("E4: a renamed daily note is left alone, and a new one takes the day")
        func aRenamedNoteIsNoLongerTodays() async throws {
            let session = try Session(["2026-12-30.md": "minutes"])
            #expect(await session.store.openNote(titled: Self.title))
            #expect(await session.store.rename(Self.id, to: "Weekly") != nil)
            #expect(await session.store.openNote(titled: Self.title))
            #expect(session.store.activeID == Self.id)
            #expect(session.store.source.isEmpty)
            #expect(try session.files() == ["2026-12-30.md": "", "Weekly.md": "minutes"])
        }

        @Test("E5: the note left behind is saved first")
        func savesTheOtherDraft() async throws {
            let session = try Session(["Other.md": "other"])
            #expect(await session.store.start())
            session.store.updateSource("other, edited")
            #expect(await session.store.openNote(titled: Self.title))
            #expect(session.store.activeID == Self.id)
            #expect(try session.files() == ["2026-12-30.md": "", "Other.md": "other, edited"])
        }

        @Test("E5: an edit made while today's note loads is saved too")
        func savesAnEditDuringTheLoad() async throws {
            let session = try Session(["Other.md": "other"])
            #expect(await session.store.start())
            let opening = Task.immediate { await session.store.openNote(titled: Self.title) }
            session.store.updateSource("late edit")
            #expect(await opening.value)
            #expect(session.store.activeID == Self.id)
            #expect(try session.files() == ["2026-12-30.md": "", "Other.md": "late edit"])
        }

        @Test("E6: today's note already open keeps its draft, caret and history")
        func keepsTheOpenDraft() async throws {
            let session = try Session()
            #expect(await session.store.openNote(titled: Self.title))
            session.store.updateSource("draft")
            let epoch = session.store.editorEpoch
            #expect(await session.store.openNote(titled: Self.title))
            #expect(session.store.source == "draft")
            #expect(session.store.editorEpoch == epoch)
        }

        @Test("E6: an edit to today's note while it is read again is kept")
        func keepsAnEditDuringTheLoad() async throws {
            let session = try Session(["2026-12-30.md": "morning"])
            #expect(await session.store.openNote(titled: Self.title))
            let epoch = session.store.editorEpoch
            let opening = Task.immediate { await session.store.openNote(titled: Self.title) }
            session.store.updateSource("morning, noon")
            #expect(await opening.value)
            #expect(session.store.source == "morning, noon")
            #expect(session.store.editorEpoch == epoch)
            #expect(await session.store.flush())
            #expect(try session.files() == ["2026-12-30.md": "morning, noon"])
        }

        @Test("R3: today's note edited on disk is read again")
        func readsWhatAnotherMacWrote() async throws {
            let session = try Session(["2026-12-30.md": "morning"])
            #expect(await session.store.openNote(titled: Self.title))
            try session.write("from the other Mac", to: "2026-12-30.md")
            #expect(await session.store.openNote(titled: Self.title))
            #expect(session.store.source == "from the other Mac")
        }

        enum Obstacle: CaseIterable { case notText, folder, link, readOnlyParent }

        @Test("E7: what can't be opened or made is reported, and no other file is", arguments: Obstacle.allCases)
        func reportsWhatItCannotOpen(_ obstacle: Obstacle) async throws {
            let session = try Session(["Other.md": "other"])
            #expect(await session.store.start())
            let url = session.repository.fileURL(for: Self.id)
            let parent = session.repository.notesDirectory.path
            switch obstacle {
            case .notText: try Data([0xFF, 0xFE, 0xFF]).write(to: url)
            case .folder: try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            case .link:
                try FileManager.default.createSymbolicLink(
                    at: url, withDestinationURL: session.repository.fileURL(for: NoteID(rawValue: "Other.md")))
            case .readOnlyParent:
                try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent)
            }
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent) }
            let before = try session.names()
            var titles: [String] = []
            var reason = ""
            session.store.onIssue = {
                guard case .open(let title, let failure) = $0 else { return }
                titles.append(title)
                reason = failure.localizedDescription
            }
            #expect(await !session.store.openNote(titled: Self.title))
            #expect(titles == [Self.title])
            if obstacle == .folder || obstacle == .link {
                #expect(reason.contains("2026-12-30.md") && !reason.contains(".tmp"))
            }
            #expect(session.store.activeID == NoteID(rawValue: "Other.md"))
            #expect(session.store.source == "other")
            #expect(try session.names() == before)
        }

        @Test("R5: today's own draft is shown even while it can't be saved")
        func aFailedSaveStillShowsTodaysDraft() async throws {
            let session = try Session()
            #expect(await session.store.openNote(titled: Self.title))
            let url = session.repository.fileURL(for: Self.id)
            try FileManager.default.removeItem(at: url)
            try FileManager.default.createDirectory(
                at: url.appending(path: "blocks"), withIntermediateDirectories: true)
            session.store.updateSource("unsaved")
            #expect(await !session.store.flush())
            #expect(await session.store.openNote(titled: Self.title))
            #expect(session.store.source == "unsaved")
            #expect(session.store.isDirty)
        }

        @Test("R5: a draft that can't be saved stays open")
        func aFailedSaveKeepsTheOtherNote() async throws {
            let session = try Session(["Other.md": "other"])
            #expect(await session.store.start())
            let other = session.repository.fileURL(for: NoteID(rawValue: "Other.md"))
            try FileManager.default.removeItem(at: other)
            try FileManager.default.createDirectory(
                at: other.appending(path: "blocks"), withIntermediateDirectories: true)
            session.store.updateSource("unsaved")
            #expect(await !session.store.openNote(titled: Self.title))
            #expect(session.store.source == "unsaved")
            #expect(session.store.isDirty)
            #expect(try session.names() == ["Other.md"])
        }

        @Test("R5: an unnamed draft that reads as today's date is still another note")
        func aFailedSaveOfALookalikeIsNotTodays() async throws {
            let session = try Session(["Untitled.md": ""])
            #expect(await session.store.start())
            let url = session.repository.fileURL(for: NoteID(rawValue: "Untitled.md"))
            try FileManager.default.removeItem(at: url)
            try FileManager.default.createDirectory(
                at: url.appending(path: "blocks"), withIntermediateDirectories: true)
            session.store.updateSource("# 2026-12-30")
            #expect(session.store.activeTitle == Self.title)
            #expect(await !session.store.openNote(titled: Self.title))
        }

        @Test("R1: the command is one of Notes' own, and its link asks nothing")
        func theCommandBelongsToNotes() {
            #expect(CommandID(rawValue: "command:open-daily-note") == .openDailyNote)
            #expect(SettingsTab.notes.ownedCommands.contains(.openDailyNote))
            #expect(!DeepLinkConsentPolicy.requiresConsent(.command(.openDailyNote)))
        }
    }
}

@MainActor
private final class Session {
    let folder: NoteFiles
    let repository: NotesRepository
    let store: NotesStore

    init(_ notes: [String: String] = [:]) throws {
        folder = try NoteFiles()
        repository = folder.repository()
        store = NotesStore(repository: repository)
        for (name, source) in notes {
            try folder.write(source, id: NoteID(rawValue: name), in: repository)
        }
    }

    isolated deinit {
        store.stop()
    }

    func write(_ source: String, to name: String) throws {
        try folder.write(source, id: NoteID(rawValue: name), in: repository)
    }

    func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: repository.notesDirectory.path).sorted()
    }

    func files() throws -> [String: String] {
        try names().reduce(into: [:]) { files, name in
            files[name] = try String(
                contentsOf: repository.fileURL(for: NoteID(rawValue: name)), encoding: .utf8)
        }
    }
}
