import AppKit
import Observation
import Testing

@testable import Bellpull

extension ClipboardSuite {
    /// Records from `NSPasteboard.withUniqueName()` boards into a scratch history.
    @MainActor
    @Suite("Capture")
    struct ClipboardCaptureTests {
        @MainActor
        private final class Capture {
            private let scratch: ScratchDirectory
            private let preferences: ScratchDefaults
            private var boards: [NSPasteboard] = []
            private let manager: ClipboardManager
            let store: ClipboardStore

            init() throws {
                scratch = try ScratchDirectory("capture")
                preferences = try ScratchDefaults("capture")
                store = ClipboardStore(directory: scratch.url.appending(path: "history"))
                manager = ClipboardManager(
                    store: store,
                    settings: AppSettings(defaults: preferences.defaults, domain: preferences.name))
            }

            isolated deinit {
                store.close()
                for board in boards { board.releaseGlobally() }
            }

            func record(_ items: [NSPasteboard.PasteboardType: Data]...) {
                let board = NSPasteboard.withUniqueName()
                boards.append(board)
                board.clearContents()
                board.writeObjects(
                    items.map { contents in
                        let item = NSPasteboardItem()
                        for (type, data) in contents { item.setData(data, forType: type) }
                        return item
                    })
                manager.record(board, copiedFrom: nil)
            }

            /// An image reaches the history from a detached task.
            func firstItem() async throws -> ClipboardItem {
                let counts = Observations { [store] in store.items.count }
                for await count in counts where count > 0 { break }
                return try #require(store.items.first)
            }

            func blobs() throws -> [String] {
                try FileManager.default.contentsOfDirectory(atPath: store.imagesDir.path)
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func anEmptyPNGAloneRecordsNothing() async throws {
            let capture = try Capture()

            capture.record([.png: Data()])
            // Nothing signals a skipped copy, so a later image that takes longer to land marks the end.
            capture.record([.tiff: try Self.tiff()])

            let item = try await capture.firstItem()
            #expect(try Self.pixelWidth(of: item) == Self.width)
            #expect(capture.store.items.count == 1)
            #expect(try capture.blobs().count == 1)
        }

        @Test(.timeLimit(.minutes(1)))
        func anEmptyPNGFallsThroughToTheTIFF() async throws {
            let capture = try Capture()

            capture.record([.png: Data(), .tiff: try Self.tiff()])

            let item = try await capture.firstItem()
            #expect(try Self.pixelWidth(of: item) == Self.width)
            #expect(try capture.blobs().count == 1)
        }

        /// The rich text has an item of its own: beside RTF on one item, AppKit offers a plain string.
        @Test(arguments: [[NSPasteboard.PasteboardType.png], [.tiff], [.png, .tiff]], [true, false])
        func emptyImagesFallThroughToTheRichText(
            _ empty: [NSPasteboard.PasteboardType], _ isRTF: Bool
        ) throws {
            let capture = try Capture()
            let source = NSAttributedString(string: "from rich text")
            let richText: [NSPasteboard.PasteboardType: Data] =
                isRTF
                ? [
                    .rtf: try #require(
                        source.rtf(
                            from: NSRange(location: 0, length: source.length), documentAttributes: [:]))
                ]
                : [.html: Data("<b>from rich text</b>".utf8)]

            capture.record(Dictionary(uniqueKeysWithValues: empty.map { ($0, Data()) }), richText)

            #expect(capture.store.items.map(\.text) == ["from rich text"])
            #expect(try capture.blobs().isEmpty)
        }

        @Test(arguments: [NSPasteboard.PasteboardType.png, .tiff])
        func aContainerCopyBesideAnEmptyImageStaysAFile(_ type: NSPasteboard.PasteboardType) throws {
            let copy = try FileCopy(in: "com.example.chat")
            copy.item.setData(Data(), forType: type)

            #expect(copy.paths(copiedFrom: "com.example.chat") == [copy.file.standardizedFileURL.path])
        }

        /// Reading a promised image makes the copying app render it.
        @Test func onlyAFileInTheCopiersContainerReadsTheImage() throws {
            let elsewhere = try FileCopy(in: "com.example.other")
            let unread = PromisedImage()
            elsewhere.item.setDataProvider(unread, forTypes: [.tiff])
            #expect(
                elsewhere.paths(copiedFrom: "com.example.chat")
                    == [elsewhere.file.standardizedFileURL.path])
            #expect(unread.requests == 0)

            let missing = try FileCopy(in: "com.example.chat")
            try FileManager.default.removeItem(at: missing.file)
            missing.item.setDataProvider(unread, forTypes: [.tiff])
            #expect(missing.paths(copiedFrom: "com.example.chat") == nil)
            #expect(unread.requests == 0)

            let staged = try FileCopy(in: "com.example.chat")
            let read = PromisedImage()
            staged.item.setDataProvider(read, forTypes: [.tiff])
            #expect(staged.paths(copiedFrom: "com.example.chat") == nil)
            #expect(read.requests == 1)
        }

        /// A damaged PNG keeps its bytes too: only an empty one counts as absent.
        @Test(.timeLimit(.minutes(1)), arguments: [true, false])
        func aPNGWithDataIsRecordedAsItIs(_ valid: Bool) async throws {
            let capture = try Capture()
            let png = valid ? try Self.png() : Data("damaged".utf8)

            capture.record([.png: png, .tiff: try Self.tiff()])

            let path = try #require(try await capture.firstItem().imagePath)
            #expect(try Data(contentsOf: URL(filePath: path)) == png)
        }

        /// One file inside an app's container, on an item the test can add an image to.
        @MainActor
        private final class FileCopy {
            private let containers: ScratchDirectory
            private let board = NSPasteboard.withUniqueName()
            let item = NSPasteboardItem()
            let file: URL

            init(in bundleID: String) throws {
                containers = try ScratchDirectory("containers")
                let folder = containers.url.appending(path: bundleID)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                file = folder.appending(path: "photo.jpg")
                try Data("x".utf8).write(to: file)
                item.setString(file.absoluteString, forType: .fileURL)
            }

            isolated deinit {
                board.releaseGlobally()
            }

            func paths(copiedFrom bundleID: String) -> [String]? {
                board.clearContents()
                board.writeObjects([item])
                return ClipboardManager.fileURLs(
                    on: board,
                    volatileRoots: ClipboardManager.volatileRoots(
                        on: board, copiedFrom: bundleID,
                        containers: containers.url.resolvingSymlinksInPath().path + "/", roots: []))
            }
        }

        @MainActor
        private final class PromisedImage: NSObject, NSPasteboardItemDataProvider {
            private(set) var requests = 0

            nonisolated func pasteboard(
                _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
                provideDataForType type: NSPasteboard.PasteboardType
            ) {
                MainActor.assumeIsolated { requests += 1 }
                item.setData(Data("tiff".utf8), forType: type)
            }
        }

        private static let width = 512

        private static func bitmap() throws -> NSBitmapImageRep {
            try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                    bytesPerRow: 0, bitsPerPixel: 0))
        }

        private static func tiff() throws -> Data { try #require(try bitmap().tiffRepresentation) }

        private static func png() throws -> Data {
            try #require(try bitmap().representation(using: .png, properties: [:]))
        }

        private static func pixelWidth(of item: ClipboardItem) throws -> Int? {
            let path = try #require(item.imagePath)
            return NSBitmapImageRep(data: try Data(contentsOf: URL(filePath: path)))?.pixelsWide
        }
    }
}
