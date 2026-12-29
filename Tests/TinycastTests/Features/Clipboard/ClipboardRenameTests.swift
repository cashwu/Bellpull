import Foundation
import SQLite3
import Testing

@testable import Tinycast

extension ClipboardSuite {
    /// E1–E9 and E12–E14 of docs/superpowers/specs/2026-12-29-clipboard-rename.md.
    @MainActor
    @Suite("Rename entries")
    final class ClipboardRenameTests {
        private let scratch: ScratchDirectory
        private let store: ClipboardStore
        private let palette = PaletteState()
        private var asked: [String] = []
        private var failures: [String] = []

        init() throws {
            scratch = try ScratchDirectory("clipboard-rename")
            store = ClipboardStore(directory: scratch.url)
            store.maxAge = ClipboardRetention.forever.maxAge
            palette.prepare(mode: .clipboard)
        }

        isolated deinit { store.close() }

        // MARK: - Storing a name

        @Test func aNameIsTidiedKeptAndChangesNothingElse_E1() async throws {
            try await seed([("older", 60), ("https://example.com/a1b2", 30), ("newer", 1)])
            let before = store.items

            await rename(try row("https://example.com/a1b2"), to: " 公司\n  地址 ")

            let id = try row("https://example.com/a1b2").id
            #expect(store.names == [id: "公司 地址"])
            #expect(store.items == before)
            try reopened { again in
                #expect(again.names == [id: "公司 地址"])
                #expect(again.items == before)
            }
            #expect(asked == [""])
            #expect(failures.isEmpty)
        }

        @Test(arguments: ["", " \n "])
        func clearingTheFieldRemovesTheName_E5(_ cleared: String) async throws {
            try await seed([("content", 5)])
            await rename(try row("content"), to: "office")
            try #require(texts("office") == ["content"])

            await rename(try row("content"), to: cleared)

            #expect(asked.last == "office")
            #expect(store.names.isEmpty)
            #expect(texts("office").isEmpty)
            #expect(try storedNames().isEmpty)
        }

        @Test func theNameFollowsTheEntry_E6() async throws {
            try await seed([("content", 5), ("other", 1)])
            let id = try row("content").id
            await rename(try row("content"), to: "office")

            store.promote(try row("content"))
            store.togglePinned(try row("content"))
            store.togglePinned(try row("content"))
            _ = try store.updateText("edited", of: try row("content"))

            #expect(store.names == [id: "office"])
            #expect(texts("office") == ["edited"])
            try reopened { #expect($0.names == [id: "office"]) }
        }

        enum Removal: CaseIterable, Sendable { case one, all, recent, expired }

        @Test(arguments: Removal.allCases)
        func aNameDoesNotKeepItsEntryAndGoesWithIt_E7(_ removal: Removal) async throws {
            try await seed([("pinned", 3), ("content", 2)])
            let pinned = try row("pinned")
            store.togglePinned(pinned)
            await rename(pinned, to: "kept")
            await rename(try row("content"), to: "office")
            try #require(try storedNames().count == 2)

            switch removal {
            case .one: store.remove(try row("content"))
            case .all: store.clearAll()
            case .recent: store.deleteUnpinned(since: Date().addingTimeInterval(-300))
            case .expired:
                store.maxAge = 60
                store.enforceLimits()
            }

            #expect(texts("") == ["pinned"])
            #expect(texts("office").isEmpty)
            #expect(try storedNames() == [pinned.id: "kept"])
        }

        // MARK: - Searching

        @Test(arguments: ["office", "FICE a", "地", "址", "a1b2", "ps", "example", "ex"])
        func theNameAndTheContentBothFindTheEntryOnce_E2(_ query: String) async throws {
            try await seed([("https://example.com/a1b2", 30), ("unrelated", 1)])
            await rename(try row("https://example.com/a1b2"), to: "Office address 地址 example")

            #expect(texts(query) == ["https://example.com/a1b2"])
        }

        @Test func aNamedEntryPastTheLoadedWindowIsFoundInDateOrder_E3() async throws {
            try await seed(
                [("office oldest", 5000), ("buried", 4000)] + (0..<1005).map { ("filler \($0)", 100) }
                    + [("office newest", 1)])
            try #require(!store.items.contains { $0.text == "buried" })
            let buried = try #require(store.search("buried", filter: .all).first)

            await rename(buried, to: "office 台北")

            #expect(texts("office") == ["office newest", "buried", "office oldest"])
            #expect(texts("北") == ["buried"])
        }

        @Test func aNamedPinLeadsTheResults() async throws {
            try await seed([("pinned", 60), ("office", 1)])
            store.togglePinned(try row("pinned"))
            await rename(try row("pinned"), to: "Office pin")

            #expect(texts("office") == ["pinned", "office"])
        }

        @Test func theFilterStillReadsTheContent_E4() async throws {
            try await seed([("https://example.com/a1b2", 1)])
            await rename(try row("https://example.com/a1b2"), to: "office")

            #expect(store.search("office", filter: .link).count == 1)
            #expect(store.search("office", filter: .image).isEmpty)
        }

        // MARK: - Selection

        @Test(arguments: [("draft final", "draft"), ("report", "")])
        func theRenamedEntryStaysSelected_E8(_ name: String, expectedQuery: String) async throws {
            try await seed([("content", 5), ("draft newer", 1)])
            await rename(try row("content"), to: "draft old")
            palette.query = "draft"
            palette.selection = 1
            let follow = palette.followToken

            await rename(try row("content"), to: name)

            #expect(palette.query == expectedQuery)
            let rows = store.search(palette.query, filter: .all)
            try #require(rows.indices.contains(palette.selection))
            #expect(rows[palette.selection].text == "content")
            #expect(palette.restoredSelection == palette.selection)
            #expect(palette.followToken != follow)
        }

        /// The list holds only the newest entries, so this one has to join it to stay selected.
        @Test(arguments: ["report", ""])
        func anEntryPastTheLoadedWindowStaysSelected_E8(_ name: String) async throws {
            try await seed([("buried", 4000)] + (0..<1005).map { ("filler \($0)", 100) })
            let buried = try #require(store.search("buried", filter: .all).first)
            try #require(store.setName("office", for: buried))
            palette.query = "office"

            await rename(buried, to: name)

            #expect(palette.query == "")
            let rows = store.search("", filter: .all)
            try #require(rows.indices.contains(palette.selection))
            #expect(rows[palette.selection].id == buried.id)
            #expect(rows.last?.id == buried.id)
        }

        @Test func anotherScreenOpenedWhileAskingKeepsItsState() async throws {
            try await seed([("content", 5), ("newer", 1)])

            await rename(try row("content"), to: "office") { [palette] in
                palette.prepare(mode: .launcher)
                palette.query = "launcher query"
                palette.selection = 2
            }

            #expect(store.names.values.sorted() == ["office"])
            #expect(palette.query == "launcher query")
            #expect(palette.selection == 2)
        }

        @Test(arguments: [nil, "office", " office "] as [String?])
        func cancellingOrSavingTheSameNameChangesNothing_E9(_ answer: String?) async throws {
            try await seed([("content", 5), ("newer", 1)])
            await rename(try row("content"), to: "office")
            palette.query = "content"
            let follow = palette.followToken
            let names = store.names

            await rename(try row("content"), to: answer)

            #expect(store.names == names)
            #expect(try storedNames() == names)
            #expect(palette.query == "content")
            #expect(palette.followToken == follow)
            #expect(failures.isEmpty)
        }

        // MARK: - Failure

        @Test func aNameThatCannotBeStoredLeavesHistoryAlone_E12() async throws {
            try await seed([("content", 5)])
            await rename(try row("content"), to: "old")
            try execute(
                """
                CREATE TRIGGER reject_name BEFORE INSERT ON item_names
                BEGIN SELECT RAISE(ABORT, 'rejected'); END
                """)
            let before = store.items
            let names = store.names

            await rename(try row("content"), to: "office")

            #expect(failures == ["Couldn’t save the entry’s name"])
            #expect(store.names == names)
            try reopened { again in
                #expect(!again.wasRebuilt)
                #expect(again.names == names)
                #expect(again.items == before)
            }
        }

        @Test func anEntryDeletedWhileAskingGetsNoName_E12() async throws {
            try await seed([("content", 5), ("other", 1)])
            let item = try row("content")

            await rename(item, to: "office") { [store] in store.remove(item) }

            #expect(failures.count == 1)
            #expect(store.names.isEmpty)
            #expect(try storedNames().isEmpty)
            #expect(texts("") == ["other"])
        }

        @Test(arguments: [false, true])
        func clearingTheNameOfADeletedEntryFailsToo_E12(reloaded: Bool) async throws {
            try await seed([("content", 5), ("other", 1)])
            let item = try row("content")
            await rename(item, to: "office")
            palette.query = "oth"

            await rename(item, to: "") { [store] in
                store.remove(item)
                if reloaded { store.load() }
            }

            #expect(failures.count == 1)
            #expect(palette.query == "oth")
        }

        @Test func aHistoryKeptOnlyInMemoryTakesNamesToo() throws {
            let blocked = scratch.url.appending(path: "not-a-folder")
            try Data().write(to: blocked)
            let memory = ClipboardStore(directory: blocked)
            try #require(!memory.isOpen)
            memory.addText("content", sourceBundleID: nil)
            let item = try #require(memory.items.first)

            #expect(memory.setName("office", for: item))

            #expect(memory.search("office", filter: .all).map(\.id) == [item.id])
        }

        // MARK: - The official build

        /// The statements the upstream store prepares, run against a file that holds names.
        @Test func theOfficialBuildStillReadsAddsAndDeletes_E13() async throws {
            try await seed([("kept", 5), ("content", 3)])
            let kept = try row("kept").id
            await rename(try row("kept"), to: "first")
            await rename(try row("content"), to: "second")

            try execute(
                """
                INSERT INTO items(id, kind, text, image_path, created_at, source_app, pinned_at)
                VALUES('\(UUID())', 'text', 'from upstream', NULL, 1, NULL, NULL);
                UPDATE items SET rowid = (SELECT COALESCE(MAX(rowid), 0) + 1 FROM items)
                WHERE id = '\(kept)';
                DELETE FROM items WHERE text = 'content' RETURNING image_path;
                """)

            #expect(try storedNames() == [kept: "first"])
            try reopened { again in
                #expect(again.items.compactMap(\.text) == ["kept", "from upstream"])
            }
        }

        @Test func anUnusedFeatureLeavesTheDatabaseAsUpstreamMadeIt() async throws {
            try await seed([("content", 5)])
            store.load()
            store.clearAll()

            #expect(try count("SELECT COUNT(*) FROM sqlite_master WHERE name LIKE 'item_names%'") == 0)
        }

        // MARK: - Reaching it

        @Test(arguments: [ClipboardItem.Kind.text, .image, .file])
        func everyKindOffersRename_E14(_ kind: ClipboardItem.Kind) {
            let item = ClipboardItem(
                id: UUID(), kind: kind, text: "/tmp/a", imagePath: nil, createdAt: .now,
                sourceBundleID: nil)
            let row = flow(answer: nil).menuItem(for: item)

            #expect(row.title == "Rename Entry")
            #expect(row.shortcut == "⌥⌘E")
        }

        @Test func optionTellsRenameFromEdit_E14() {
            func chord(option: Bool, shift: Bool = false) -> PaletteShortcut? {
                PaletteShortcut.resolve(
                    command: true, shift: shift, option: option, control: false, isDeleteKey: false,
                    matches: { $0 == "e" })
            }
            #expect(chord(option: true) == .rename)
            #expect(chord(option: false) == .edit)
            #expect(chord(option: true, shift: true) == nil)
            #expect(PaletteShortcut.rename.requiresExpanded)
            #expect(PaletteShortcut.rename.closesMenu)
        }

        // MARK: - Helpers

        private func texts(_ query: String) -> [String?] {
            store.search(query, filter: .all).map(\.text)
        }

        private func flow(
            answer: String?, during dialog: @escaping () -> Void = {}
        ) -> ClipboardRename {
            ClipboardRename(
                store: store, palette: palette,
                ask: {
                    self.asked.append($0)
                    dialog()
                    return answer
                },
                showFailure: { self.failures.append($0) })
        }

        private func rename(
            _ item: ClipboardItem, to answer: String?, during dialog: @escaping () -> Void = {}
        ) async {
            await flow(answer: answer, during: dialog).rename(item)
        }

        private func seed(_ entries: [(text: String, minutesAgo: Double)]) async throws {
            let now = Date()
            let count = await store.importEntries(
                entries.map {
                    ClipboardItem(
                        id: UUID(), kind: .text, text: $0.text, imagePath: nil,
                        createdAt: now.addingTimeInterval(-$0.minutesAgo * 60), sourceBundleID: nil)
                })
            try #require(count == entries.count)
        }

        private func row(_ text: String) throws -> ClipboardItem {
            try #require(store.items.first { $0.text == text })
        }

        private func reopened(_ body: (ClipboardStore) throws -> Void) throws {
            let again = ClipboardStore(directory: scratch.url)
            defer { again.close() }
            again.maxAge = ClipboardRetention.forever.maxAge
            again.load()
            try body(again)
        }

        private func storedNames() throws -> [UUID: String] {
            try #require(ClipboardNames.read(inDatabaseAt: store.dbURL))
        }

        private func execute(_ sql: String) throws {
            try withDatabase { try #require(sqlite3_exec($0, sql, nil, nil, nil) == SQLITE_OK) }
        }

        private func count(_ sql: String) throws -> Int {
            try withDatabase { db in
                var stmt: OpaquePointer?
                defer { sqlite3_finalize(stmt) }
                try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK)
                try #require(sqlite3_step(stmt) == SQLITE_ROW)
                return Int(sqlite3_column_int64(stmt, 0))
            }
        }

        private func withDatabase<T>(_ body: (OpaquePointer?) throws -> T) throws -> T {
            var db: OpaquePointer?
            defer { sqlite3_close_v2(db) }
            try #require(sqlite3_open_v2(store.dbURL.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            return try body(db)
        }
    }
}
