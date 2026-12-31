import Foundation
import Testing

@testable import Bellpull

extension ClipboardSuite {
    /// E1–E10 and E12 of docs/superpowers/specs/2026-12-29-clipboard-delete-recent.md.
    @MainActor
    @Suite("Delete recent entries")
    final class ClipboardRecentDeletionTests {
        private let scratch: ScratchDirectory
        private let store: ClipboardStore
        private let now = Date()
        private var asked: [ClipboardRecentSpan] = []
        private var deletions = 0

        init() throws {
            scratch = try ScratchDirectory("clipboard-recent")
            store = ClipboardStore(directory: scratch.url)
            store.maxAge = ClipboardRetention.forever.maxAge
        }

        isolated deinit { store.close() }

        @Test(arguments: [
            (ClipboardRecentSpan.fiveMinutes, ["6m", "16m", "31m", "61m", "25h"]),
            (.fifteenMinutes, ["16m", "31m", "61m", "25h"]),
            (.thirtyMinutes, ["31m", "61m", "25h"]),
            (.hour, ["61m", "25h"]),
            (.day, ["25h"])
        ])
        func eachSpanDeletesOnlyWhatIsInsideIt_E1(_ span: ClipboardRecentSpan, kept: [String]) async throws {
            try await seed([
                ("25h", 25 * 60), ("61m", 61), ("31m", 31), ("16m", 16), ("6m", 6), ("4m", 4)
            ])

            await deletion().delete(span)

            #expect(texts == kept)
            #expect(try reopenedTexts() == kept)
            #expect(asked == [span])
            #expect(deletions == 1)
        }

        @Test func pinnedEntriesInsideTheSpanStay_E2() async throws {
            try await seed([("old", 60), ("pinned", 2), ("recent", 1)])
            store.togglePinned(try row("pinned"))

            await deletion().delete(.fiveMinutes)

            #expect(texts == ["pinned", "old"])
            #expect(try reopenedTexts() == ["pinned", "old"])
        }

        @Test func anOldEntryUsedAgainCountsAsRecent_E3() async throws {
            try await seed([("used", 7 * 24 * 60), ("untouched", 60)])
            store.promote(try row("used"))

            await deletion().delete(.fiveMinutes)

            #expect(texts == ["untouched"])
        }

        @Test func cancellingKeepsEverything_E4() async throws {
            try await seed([("old", 60), ("recent", 1)])
            var drained = false

            await deletion(answer: false, pending: { drained = true }).delete(.day)

            #expect(asked == [.day])
            #expect(texts == ["recent", "old"])
            #expect(try reopenedTexts() == ["recent", "old"])
            #expect(!drained)
            #expect(deletions == 0)
        }

        @Test func aCopyThePollerHasNotSeenIsDeletedToo_E5() async throws {
            try await seed([("old", 60)])

            await deletion(pending: { [store] in store.addText("secret", sourceBundleID: nil) })
                .delete(.fiveMinutes)

            #expect(texts == ["old"])
            #expect(try reopenedTexts() == ["old"])
        }

        @Test func theSpanIsMeasuredFromWhenItWasChosen_E6() async throws {
            try await seed([("old", 60), ("edge", 4)])
            var clock = now
            let deletion = ClipboardRecentDeletion(
                store: store, recordPendingCopy: {},
                confirm: { [now] _ in
                    clock = now.addingTimeInterval(600)
                    return true
                },
                onDeleted: {}, now: { clock })

            await deletion.delete(.fiveMinutes)

            #expect(texts == ["old"])
        }

        @Test func olderEntriesRefillTheListWhenMostOfItGoes_E7() async throws {
            let old = (0..<50).map { ("old \($0)", 120 + Double($0)) }
            try await seed(old + (0..<1005).map { ("new \($0)", 1) })
            try #require(!store.items.contains { $0.text == "old 0" })

            await deletion().delete(.hour)

            #expect(texts == old.map(\.0))
        }

        @Test(.timeLimit(.minutes(1)))
        func imagesLoseTheirFilesAndALateCaptureStaysOut_E8() async throws {
            let captured = store.captureGeneration
            let counts = Observations { self.store.items.count }
            store.addImage(Data("png".utf8), sourceBundleID: nil, capture: captured)
            for await count in counts where count > 0 { break }
            let blob = try #require(store.items.first.flatMap(store.imageURL))
            try #require(FileManager.default.fileExists(atPath: blob.path))

            await deletion().delete(.fiveMinutes)
            store.addImage(Data("late".utf8), sourceBundleID: nil, capture: captured)

            #expect(store.items.isEmpty)
            let deadline = ContinuousClock.now + .seconds(5)
            while FileManager.default.fileExists(atPath: blob.path), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: store.imagesDir.path).isEmpty)
        }

        @Test func turningHistoryOffWhileAskingStillDeletes_E9() async throws {
            try await seed([("old", 60), ("recent", 1)])
            let deletion = ClipboardRecentDeletion(
                store: store, recordPendingCopy: {},
                confirm: { [store] _ in
                    store.close()
                    return true
                },
                onDeleted: {})

            await deletion.delete(.fiveMinutes)

            #expect(!store.isOpen)
            #expect(try reopenedTexts() == ["old"])
        }

        @Test func searchForgetsWhatWasDeleted_E10() async throws {
            try await seed([("receipt old", 60), ("receipt recent", 1)])
            try #require(store.search("receipt", filter: .all).count == 2)

            await deletion().delete(.fiveMinutes)

            #expect(store.search("receipt", filter: .all).map(\.text) == ["receipt old"])
        }

        enum Reuse: CaseIterable, Sendable { case usedFromHistory, textCopiedAgain, fileCopiedAgain }

        @Test(arguments: Reuse.allCases)
        func usingTheNewestEntryAgainMakesItRecent_E12(_ reuse: Reuse) async throws {
            let kind: ClipboardItem.Kind = reuse == .fileCopiedAgain ? .file : .text
            try await seed([("/tmp/old", 60), ("/tmp/secret", 10)], kind: kind)
            let newest = try #require(store.items.first)

            switch reuse {
            case .usedFromHistory: store.promote(newest)
            case .textCopiedAgain: store.addText("/tmp/secret", sourceBundleID: nil)
            case .fileCopiedAgain: store.addFiles(["/tmp/secret"], sourceBundleID: nil)
            }
            #expect(store.items.map(\.id).first == newest.id)
            #expect(store.items.count == 2)
            await deletion().delete(.fiveMinutes)

            #expect(texts == ["/tmp/old"])
            #expect(try reopenedTexts() == ["/tmp/old"])
        }

        @Test(arguments: [false, true])
        func aHistoryKeptOnlyInMemoryKeepsItsPins(fileOpensAgain: Bool) async throws {
            let blocked = scratch.url.appending(path: "not-a-folder")
            try Data().write(to: blocked)
            let memory = ClipboardStore(directory: blocked)
            try #require(!memory.isOpen)
            memory.addText("pinned", sourceBundleID: nil)
            memory.togglePinned(try #require(memory.items.first))
            memory.addText("recent", sourceBundleID: nil)

            if fileOpensAgain { try FileManager.default.removeItem(at: blocked) }

            await ClipboardRecentDeletion(
                store: memory, recordPendingCopy: {}, confirm: { _ in true }, onDeleted: {}
            ).delete(.fiveMinutes)

            #expect(memory.items.map(\.text) == ["pinned"])
        }

        @Test func theActionOffersEverySpan() throws {
            let item = deletion().menuItem

            #expect(item.title == "Delete Recent Entries…")
            #expect(item.isDestructive)
            let spans = try #require(item.submenu).content.items
            #expect(
                spans.map(\.title) == [
                    "Last 5 Minutes", "Last 15 Minutes", "Last 30 Minutes", "Last Hour", "Last 24 Hours"
                ])
            #expect(
                ClipboardRecentSpan.hour.confirmation
                    == "Are you sure you want to delete the entries from the last hour? "
                    + "Pinned entries are kept.")
        }

        private var texts: [String?] { store.search("", filter: .all).map(\.text) }

        private func deletion(
            answer: Bool = true, pending: @escaping () -> Void = {}
        ) -> ClipboardRecentDeletion {
            ClipboardRecentDeletion(
                store: store, recordPendingCopy: pending,
                confirm: {
                    self.asked.append($0)
                    return answer
                },
                onDeleted: { self.deletions += 1 })
        }

        private func seed(
            _ entries: [(text: String, minutesAgo: Double)], kind: ClipboardItem.Kind = .text
        ) async throws {
            let count = await store.importEntries(
                entries.map {
                    ClipboardItem(
                        id: UUID(), kind: kind, text: $0.text, imagePath: nil,
                        createdAt: now.addingTimeInterval(-$0.minutesAgo * 60), sourceBundleID: nil)
                })
            try #require(count == entries.count)
        }

        private func row(_ text: String) throws -> ClipboardItem {
            try #require(store.items.first { $0.text == text })
        }

        /// What the file holds, not only what the open store shows.
        private func reopenedTexts() throws -> [String?] {
            let reopened = ClipboardStore(directory: scratch.url)
            defer { reopened.close() }
            reopened.maxAge = ClipboardRetention.forever.maxAge
            reopened.load()
            return reopened.search("", filter: .all).map(\.text)
        }
    }
}
