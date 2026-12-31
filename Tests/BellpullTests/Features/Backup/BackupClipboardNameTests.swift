import Foundation
import SQLite3
import Testing

@testable import Bellpull

extension BackupSuite {
    /// E10 and E11 of docs/superpowers/specs/2026-12-29-clipboard-rename.md.
    @MainActor
    @Suite("Clipboard names")
    struct BackupClipboardNameTests {
        private let scratch: ScratchDirectory
        private var root: URL { scratch.url }
        private var bundle: BackupBundle { BackupBundle(root: root.appending(path: "staging")) }

        init() throws {
            scratch = try ScratchDirectory("backup-clipboard-names")
        }

        @Test func namesReturnWithTheirEntries_E10() async throws {
            let source = ClipboardStore(directory: root.appending(path: "source"))
            defer { source.close() }
            let file = root.appending(path: "report.pdf")
            try Data("pdf".utf8).write(to: file)
            let image = source.imagesDir.appending(path: "\(UUID()).png")
            try Data("png".utf8).write(to: image)
            let count = await source.importEntries([
                ClipboardItem(text: "content", sourceBundleID: nil),
                ClipboardItem(text: "unnamed", sourceBundleID: nil),
                ClipboardItem(imagePath: image.path, sourceBundleID: nil),
                ClipboardItem(filePath: file.path, sourceBundleID: nil)
            ])
            try #require(count == 4)
            for (kind, name) in [
                (ClipboardItem.Kind.text, "a text"), (.image, "an image"), (.file, "a file")
            ] {
                let item = try #require(source.items.first { $0.kind == kind && $0.text != "unnamed" })
                try #require(source.setName(name, for: item))
            }

            try export(source)
            let restored = ClipboardStore(directory: root.appending(path: "restored"))
            defer { restored.close() }
            #expect(await BackupApplier.importClipboard(bundle, into: restored).inserted == 4)
            restored.load()

            #expect(named(restored) == ["a file", "a text", "an image"])
            #expect(restored.search("a text", filter: .all).map(\.text) == ["content"])
            #expect(restored.search("an image", filter: .all).map(\.kind) == [.image])
            #expect(restored.search("a file", filter: .all).map(\.text) == [file.path])
        }

        @Test func aBackupFromBeforeNamesStillRestores_E11() async throws {
            try bundle.prepare([.clipboard])
            let line = #"{"createdAt":"2026-01-02T03:04:05Z","kind":"text","text":"content"}"#
            try Data((line + "\n").utf8).write(to: bundle.clipboardItemsURL)
            try #require(Array(bundle.clipboardItems()).count == 1)
            let store = ClipboardStore(directory: root.appending(path: "restored"))
            defer { store.close() }
            store.maxAge = ClipboardRetention.forever.maxAge

            #expect(await BackupApplier.importClipboard(bundle, into: store).inserted == 1)
            store.load()

            #expect(store.items.map(\.text) == ["content"])
            #expect(store.names.isEmpty)
        }

        @Test func anEntryAlreadyInHistoryKeepsItsOwnName_E11() async throws {
            let source = ClipboardStore(directory: root.appending(path: "source"))
            defer { source.close() }
            source.addText("content", sourceBundleID: nil)
            try #require(source.setName("from backup", for: try #require(source.items.first)))
            try export(source)
            let store = ClipboardStore(directory: root.appending(path: "restored"))
            defer { store.close() }
            store.addText("content", sourceBundleID: nil)
            try #require(store.setName("current", for: try #require(store.items.first)))

            #expect(await BackupApplier.importClipboard(bundle, into: store).inserted == 0)
            store.load()

            #expect(named(store) == ["current"])
            #expect(store.items.count == 1)
        }

        /// A repeat of an older copy is one entry after a restore, and the name was on the newer one.
        @Test func aNameOnARepeatedCopyIsRestoredToo_E10() async throws {
            let source = ClipboardStore(directory: root.appending(path: "source"))
            defer { source.close() }
            for text in ["content", "other", "content"] { source.addText(text, sourceBundleID: nil) }
            try #require(source.items.count == 3)
            try #require(source.setName("office", for: try #require(source.items.first)))
            try export(source)
            let store = ClipboardStore(directory: root.appending(path: "restored"))
            defer { store.close() }

            #expect(await BackupApplier.importClipboard(bundle, into: store).inserted == 2)
            store.load()

            #expect(store.search("office", filter: .all).map(\.text) == ["content"])
        }

        @Test func namesThatCannotBeRestoredAreReportedAndHistoryStays_E12() async throws {
            let source = ClipboardStore(directory: root.appending(path: "source"))
            defer { source.close() }
            source.addText("content", sourceBundleID: nil)
            try #require(source.setName("office", for: try #require(source.items.first)))
            try export(source)
            let store = ClipboardStore(directory: root.appending(path: "restored"))
            defer { store.close() }
            var db: OpaquePointer?
            defer { sqlite3_close_v2(db) }
            try #require(sqlite3_open_v2(store.dbURL.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            try #require(
                sqlite3_exec(db, "CREATE VIEW item_names AS SELECT 1 AS other", nil, nil, nil) == SQLITE_OK)

            let result = await BackupApplier.importClipboard(bundle, into: store)
            store.load()

            #expect(result.inserted == 1)
            #expect(!result.namesRestored)
            #expect(store.items.map(\.text) == ["content"])
        }

        private func named(_ store: ClipboardStore) -> [String] { store.names.values.sorted() }

        private func export(_ store: ClipboardStore) throws {
            let plan = BackupComposer.Plan(
                categories: [.clipboard], appVersion: "1", clipboardDatabase: store.dbURL)
            _ = try BackupComposer.write(plan, into: bundle)
        }
    }
}
