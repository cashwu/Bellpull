import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Tinycast

extension ScreenshotSuite {
    @Suite("Pasteboard", .timeLimit(.minutes(1)))
    @MainActor
    struct ScreenshotPasteboardTests {
        private let scratch: ScratchDirectory
        private let folder: ScreenshotFolder
        private let board = NSPasteboard.withUniqueName()

        init() throws {
            scratch = try ScratchDirectory("screenshots-board")
            folder = try ScreenshotFolder(scratch.url.appending(path: "A"))
            board.clearContents()
            board.setString("before", forType: .string)
        }

        private func write(_ name: String) async -> ScreenshotPasteboard.Outcome {
            await ScreenshotPasteboard.write(folder.url.appending(path: name), to: board)
        }

        private func fileName() -> String? {
            (board.readObjects(forClasses: [NSURL.self]) as? [URL])?.first?.lastPathComponent
        }

        @Test("E15: a PNG goes over byte for byte with its file, unmarked")
        func png() async throws {
            let data = try folder.addPicture("a.png", .png, minute: 1)
            #expect(await write("a.png") == .written)
            #expect(board.data(forType: .png) == data)
            #expect(fileName() == "a.png")
            #expect(board.string(forType: .string) != "before")
            #expect(!(board.types ?? []).contains { $0.rawValue.contains("tinycast") })
        }

        @Test("E16: another format goes over as a PNG", arguments: [UTType.heic, .jpeg, .tiff])
        func converted(type: UTType) async throws {
            try folder.addPicture("a.heic", type, minute: 1)
            #expect(await write("a.heic") == .written)
            let png = try #require(board.data(forType: .png))
            #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
            let picture = try #require(NSBitmapImageRep(data: png))
            #expect((picture.pixelsWide, picture.pixelsHigh) == (64, 32))
            #expect(fileName() == "a.heic")
        }

        @Test("R12: a photo keeps the way up it is shown")
        func orientation() async throws {
            try folder.addPicture("a.jpg", .jpeg, minute: 1, orientation: .right)
            #expect(await write("a.jpg") == .written)
            let png = try #require(board.data(forType: .png))
            let picture = try #require(NSBitmapImageRep(data: png))
            #expect((picture.pixelsWide, picture.pixelsHigh) == (32, 64))
            #expect(try #require(picture.colorAt(x: 16, y: 8)).redComponent > 0.8)
            #expect(try #require(picture.colorAt(x: 16, y: 56)).blueComponent > 0.8)
        }

        @Test("E16: a file no decoder reads goes over as a file alone")
        func damaged() async throws {
            try folder.add("a.heic", text: "not a picture", minute: 1)
            #expect(await write("a.heic") == .written)
            #expect(board.data(forType: .png) == nil)
            #expect(fileName() == "a.heic")
        }

        @Test("E17: a deleted file leaves the pasteboard alone")
        func missing() async {
            let count = board.changeCount
            #expect(await write("gone.png") == .missing)
            #expect(board.changeCount == count)
            #expect(board.string(forType: .string) == "before")
        }

        @Test("E26: something copied while the image converts stays on the pasteboard")
        func copiedMeanwhile() async throws {
            try folder.addPicture("a.heic", .heic, minute: 1)
            let writing = Task { await write("a.heic") }
            // The write has begun, and waits for the main actor to come back with its result.
            await Task.yield()
            board.clearContents()
            board.setString("newer", forType: .string)
            #expect(await writing.value == .superseded)
            #expect(board.string(forType: .string) == "newer")
        }

        @Test("R25: a cancelled write changes nothing")
        func cancelled() async throws {
            try folder.addPicture("a.heic", .heic, minute: 1)
            let writing = Task { await write("a.heic") }
            writing.cancel()
            #expect(await writing.value == .superseded)
            #expect(board.string(forType: .string) == "before")
        }
    }
}
