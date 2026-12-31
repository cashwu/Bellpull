import AppKit
import Testing

@testable import Bellpull

extension ClipboardSuite {
    @MainActor
    @Suite("Form Paste")
    final class ClipboardFormPasteTests {
        private let scratch: ScratchDirectory
        private let store: ClipboardStore
        private let palette = PaletteState()
        private let board = NSPasteboard.withUniqueName()
        private var closedPreviews = 0
        private var unavailable: [ClipboardItem.ID] = []
        private var failedCounts: [Int] = []

        init() throws {
            scratch = try ScratchDirectory("clipboard-form-paste")
            store = ClipboardStore(directory: scratch.url)
        }

        isolated deinit {
            store.close()
            board.releaseGlobally()
        }

        @Test("E17: pasting returns to the form with the item, closing any preview")
        func pastingReturnsWithTheItem() throws {
            let item = try openHistory()
            formPaste.paste(item)
            #expect(board.string(forType: .string) == "abc")
            #expect(board.types?.contains(ClipboardManager.internalType) == true)
            #expect(palette.mode == .quicklinkEditor)
            #expect(palette.formReturn == FormReturn(selection: caret, pasting: board.changeCount))
            #expect(closedPreviews == 1)
            #expect(store.items.first?.id == item.id, "a paste promotes the item, as it does elsewhere")
            #expect(failedCounts.isEmpty && unavailable.isEmpty)
        }

        @Test("R14: Paste as Plain Text puts only a file's path on the pasteboard")
        func plainTextPastesAPath() throws {
            let file = scratch.url.appending(path: "note.txt")
            try "x".write(to: file, atomically: true, encoding: .utf8)
            try openHistory()
            store.addFiles([file.path], sourceBundleID: nil)
            formPaste.pasteAsPlainText(try #require(store.items.first))
            #expect(board.string(forType: .string) == file.path)
            #expect(board.types?.contains(.fileURL) == false)
            #expect(palette.formReturn == FormReturn(selection: caret, pasting: board.changeCount))
        }

        @Test("E22: copying returns to the form without pasting")
        func copyingOnlyReturns() throws {
            let item = try openHistory()
            formPaste.copy(item)
            #expect(board.string(forType: .string) == "abc")
            #expect(palette.mode == .quicklinkEditor)
            #expect(palette.formReturn == FormReturn(selection: caret, pasting: nil))
            #expect(closedPreviews == 1)
            #expect(failedCounts.isEmpty && unavailable.isEmpty)
        }

        @Test("E23: with no text field to paste into, the item stays on the pasteboard and says so")
        func aFormWithoutACaretReportsIt() throws {
            let item = try openHistory(selection: nil)
            formPaste.paste(item)
            #expect(board.string(forType: .string) == "abc")
            #expect(palette.mode == .quicklinkEditor)
            #expect(palette.formReturn == nil)
            #expect(failedCounts == [board.changeCount])
        }

        @Test(
            "E24: an image or file gone from disk reports it and still returns",
            .timeLimit(.minutes(1)), arguments: [true, false], [true, false])
        func aVanishedItemReturnsWithoutPasting(_ isImage: Bool, _ pastes: Bool) async throws {
            try openHistory()
            let item = try await isImage ? addImage() : addFile()
            try FileManager.default.removeItem(atPath: try #require(item.imagePath ?? item.filePath))
            let untouched = board.changeCount
            if pastes { formPaste.paste(item) } else { formPaste.copy(item) }
            #expect(board.changeCount == untouched)
            #expect(unavailable == [item.id])
            #expect(failedCounts.isEmpty)
            #expect(palette.mode == .quicklinkEditor)
            #expect(palette.formReturn == FormReturn(selection: caret, pasting: nil))
            #expect(closedPreviews == 1)
        }

        @Test("E24: an image still there closes its preview and is pasted", .timeLimit(.minutes(1)))
        func anImagePastes() async throws {
            try openHistory()
            let item = try await addImage()
            formPaste.paste(item)
            #expect(board.data(forType: .png) == Data("png".utf8))
            #expect(palette.formReturn == FormReturn(selection: caret, pasting: board.changeCount))
            #expect(closedPreviews == 1)
            #expect(unavailable.isEmpty)
        }

        private func addFile() throws -> ClipboardItem {
            let file = scratch.url.appending(path: "gone.txt")
            try "x".write(to: file, atomically: true, encoding: .utf8)
            store.addFiles([file.path], sourceBundleID: nil)
            return try #require(store.items.first)
        }

        private func addImage() async throws -> ClipboardItem {
            let before = store.items.count
            let counts = Observations { self.store.items.count }
            store.addImage(Data("png".utf8), sourceBundleID: nil, capture: store.captureGeneration)
            for await count in counts where count > before { break }
            return try #require(store.items.first)
        }

        private let caret = NSRange(location: 2, length: 1)

        private var formPaste: ClipboardFormPaste {
            ClipboardFormPaste(
                store: store, palette: palette, pasteboard: board,
                closeQuickLook: { self.closedPreviews += 1 },
                reportUnavailable: { self.unavailable.append($0.id) },
                reportFailedPaste: { self.failedCounts.append($0) })
        }

        /// "abc" sits below a newer entry, so a promotion shows.
        @discardableResult
        private func openHistory(selection: NSRange? = NSRange(location: 2, length: 1)) throws -> ClipboardItem
        {
            store.addText("abc", sourceBundleID: nil)
            let item = try #require(store.items.first)
            store.addText("newer", sourceBundleID: nil)
            palette.prepare(mode: .quicklinkEditor)
            palette.push(mode: .clipboard, fieldSelection: selection)
            return item
        }
    }
}
