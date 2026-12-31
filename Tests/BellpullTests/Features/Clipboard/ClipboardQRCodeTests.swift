import AppKit
import CoreImage
import Testing
import UniformTypeIdentifiers

@testable import Bellpull

extension ClipboardSuite {
    /// E1–E10 of docs/superpowers/specs/2026-12-30-clipboard-qr-code.md. Reading runs the bundled
    /// helper unless a test needs to hold it.
    @MainActor
    @Suite("QR codes in images")
    final class ClipboardQRCodeTests {
        nonisolated private static let link = "https://example.com/a?b=1&c=中文"
        nonisolated private static let binary = Data([0xff, 0xfe, 0x00, 0x01, 0x02, 0x80])

        private let scratch: ScratchDirectory
        private let board = NSPasteboard.withUniqueName()
        private var messages: [String] = []
        private var unavailable: [ClipboardItem.ID] = []

        init() throws {
            scratch = try ScratchDirectory("clipboard-qr-code")
            board.clearContents()
            board.setString("earlier copy", forType: .string)
        }

        isolated deinit { board.releaseGlobally() }

        // MARK: - The Actions row

        @Test(arguments: [
            (ClipboardItem(imagePath: "/tmp/shot.png", sourceBundleID: nil), true),
            (ClipboardItem(filePath: "/tmp/shot.png", sourceBundleID: nil), true),
            (ClipboardItem(text: "hello", sourceBundleID: nil), false),
            (ClipboardItem(filePath: "/tmp/report.pdf", sourceBundleID: nil), false)
        ])
        func onlyImagesOfferTheAction_E1(_ item: ClipboardItem, _ offered: Bool) {
            var performed: [ClipboardItem.ID] = []
            let row = ClipboardQRCodeCopy.menuItem(for: item) { performed.append($0.id) }

            #expect((row != nil) == offered)
            #expect(row?.shortcut == nil)
            row?.action()
            #expect(performed == (offered ? [item.id] : []))
        }

        // MARK: - Reading and copying

        @Test(.timeLimit(.minutes(1)), arguments: [ClipboardItem.Kind.image, .file])
        func aCodeIsCopiedAsAnOrdinaryCopy_E2(_ kind: ClipboardItem.Kind) async throws {
            let url = try write(width: 400, height: 400, [Code(Self.link, x: 100, y: 100)])
            let item =
                kind == .image
                ? ClipboardItem(imagePath: url.path, sourceBundleID: nil)
                : ClipboardItem(filePath: url.path, sourceBundleID: nil)

            await flow().start(item).value

            #expect(board.string(forType: .string) == Self.link)
            #expect(board.types?.contains(ClipboardManager.internalType) == false)
            #expect(messages == ["Copied text from 1 QR code"])
        }

        @Test(.timeLimit(.minutes(1)))
        func severalCodesAreCopiedOnceEachInReadingOrder_E3() async throws {
            let item = try image(
                width: 1000, height: 700,
                [
                    Code("lower", x: 700, y: 450), Code("upper right", x: 650, y: 50),
                    Code("upper left", x: 50, y: 70), Code("upper left", x: 300, y: 450)
                ])

            await flow().start(item).value

            #expect(board.string(forType: .string) == "upper left\nupper right\nlower")
            #expect(messages == ["Copied text from 3 QR codes"])
        }

        /// Vertical positions are easy to misread once codes are uneven: one level with a taller code can
        /// still lie below another.
        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                [Code("1", x: 50, y: 50, side: 500), Code("2", x: 700, y: 40, side: 150)],
                [
                    Code("1", x: 20, y: 20, side: 600), Code("2", x: 800, y: 60),
                    Code("3", x: 795, y: 350)
                ],
                // As in a tilted photo of a sheet, where neighbouring rows overlap a little.
                [
                    Code("1", x: 50, y: 50, side: 250), Code("2", x: 350, y: 95, side: 250),
                    Code("3", x: 50, y: 310, side: 250), Code("4", x: 350, y: 355, side: 250)
                ]
            ])
        func unevenCodesKeepReadingOrder_E3(_ codes: [Code]) async throws {
            await flow().start(try image(width: 1200, height: 700, codes)).value

            let numbers = (1...codes.count).map(String.init)
            #expect(board.string(forType: .string) == numbers.joined(separator: "\n"))
        }

        @Test(.timeLimit(.minutes(1)))
        func moreTextThanCopyTextAllowsIsStillCopied_E3() async throws {
            let codes = (0..<16).map { index in
                Code(
                    "\(index)" + String(repeating: "/a", count: 1100), x: 60 + index % 4 * 1000,
                    y: 60 + index / 4 * 1000, side: 900)
            }

            await flow().start(try image(width: 4100, height: 4100, codes)).value

            let copied = try #require(board.string(forType: .string))
            #expect(copied.utf8.count > 32_000)
            #expect(copied.split(separator: "\n").allSatisfy { $0.hasSuffix("/a") })
        }

        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                (6016, 3384, Code(link, x: 5000, y: 2500, side: 120)),
                (1200, 20_000, Code(link, x: 500, y: 15_000, side: 150)),
                // Across the line between two regions, and at the far corner.
                (6016, 3384, Code(link, x: 2000, y: 2000, side: 120)),
                (6016, 3384, Code(link, x: 5880, y: 3250, side: 120))
            ])
        func aSmallCodeInALargeImageIsFound_E4(_ width: Int, _ height: Int, _ code: Code) async throws {
            await flow().start(try image(width: width, height: height, [code])).value

            #expect(board.string(forType: .string) == Self.link)
            #expect(messages == ["Copied text from 1 QR code"])
        }

        @Test(.timeLimit(.minutes(1)), arguments: [CIColor.black, .white])
        func aCodeOnATransparentBackgroundIsFound_E5(_ color: CIColor) async throws {
            let code = Code(Self.link, x: 60, y: 60, color: color)

            await flow().start(try image(width: 320, height: 320, [code], background: .clear)).value

            #expect(board.string(forType: .string) == Self.link)
        }

        @Test(.timeLimit(.minutes(1)))
        func anImageWithoutACodeSaysSo_E6() async throws {
            await flow().start(try image(width: 400, height: 400, [])).value

            expectNothingCopied(["No QR code found"])
        }

        @Test(.timeLimit(.minutes(1)))
        func aDamagedImageFails_E7() async throws {
            let url = scratch.url.appending(path: "damaged.png")
            try Data("x".utf8).write(to: url)

            await flow().start(ClipboardItem(imagePath: url.path, sourceBundleID: nil)).value

            expectNothingCopied(["Couldn’t read the QR code"])
        }

        /// Padded past the end of the PNG, so nothing but its size keeps the code from being read.
        @Test(.timeLimit(.minutes(1)))
        func aFileOverTheSizeLimitFails_E7() async throws {
            let url = try write(width: 400, height: 400, [Code(Self.link, x: 100, y: 100)])
            let file = try FileHandle(forWritingTo: url)
            try file.truncate(atOffset: 32_000_001)
            try file.close()

            await flow().start(ClipboardItem(imagePath: url.path, sourceBundleID: nil)).value

            expectNothingCopied(["Couldn’t read the QR code"])
        }

        @Test(.timeLimit(.minutes(1)))
        func aCodeThatHoldsNoTextFails_E7() async throws {
            let binary = Code(Self.binary, x: 100, y: 100)

            await flow().start(try image(width: 400, height: 400, [binary])).value

            expectNothingCopied(["Couldn’t read the QR code"])
        }

        @Test(.timeLimit(.minutes(1)))
        func aCodeThatHoldsNoTextLeavesTheOthers_E7() async throws {
            let codes = [Code(Self.binary, x: 50, y: 100), Code("text", x: 500, y: 100)]

            await flow().start(try image(width: 800, height: 400, codes)).value

            #expect(board.string(forType: .string) == "text")
            #expect(messages == ["Copied text from 1 QR code"])
        }

        @Test(.timeLimit(.minutes(1)))
        func aDeletedImageIsReportedAsUnavailable_E8() async throws {
            let item = try image(width: 400, height: 400, [Code(Self.link, x: 100, y: 100)])
            try FileManager.default.removeItem(atPath: try #require(item.imagePath))

            await flow().start(item).value

            #expect(unavailable == [item.id])
            expectNothingCopied([])
        }

        // MARK: - While reading

        @Test(.timeLimit(.minutes(1)))
        func aNewerCopyIsKept_E9() async throws {
            let item = try image(width: 40, height: 40, [])
            let task = flow { _ in [Self.link] }.start(item)
            // Before the task has run at all, so the pasteboard has to be noted by `start` itself.
            Paster.copyPlainText("newer copy", to: board)
            await task.value

            #expect(board.string(forType: .string) == "newer copy")
            #expect(messages == ["Clipboard changed, QR code not copied"])
        }

        @Test(.timeLimit(.minutes(1)), arguments: [false, true])
        func onlyTheLatestReadCopiesAndSpeaks_E10(failing: Bool) async throws {
            let item = try image(width: 40, height: 40, [])
            let (started, signal) = AsyncStream.makeStream(of: Void.self)
            let (gate, open) = AsyncStream.makeStream(of: Void.self)
            // Answers after the cancellation, as a helper that has just finished does.
            let task = flow { _ in
                signal.yield()
                await Task.detached { for await _ in gate { return } }.value
                if failing { throw ClipboardTextWorker.Failure.recognition }
                return ["first"]
            }.start(item)
            for await _ in started { break }
            let second = flow { _ in [] }.start(item, replacing: task)
            await second.value
            open.yield()
            await task.value

            expectNothingCopied(["No QR code found"])
        }

        // MARK: - Fixtures

        struct Code: Sendable {
            let content: Data
            let x: Int
            let y: Int
            let side: Int
            let color: CIColor

            /// `x` and `y` run from the image's top left corner.
            init(_ content: Data, x: Int, y: Int, side: Int = 200, color: CIColor = .black) {
                self.content = content
                self.x = x
                self.y = y
                self.side = side
                self.color = color
            }

            init(_ content: String, x: Int, y: Int, side: Int = 200, color: CIColor = .black) {
                self.init(Data(content.utf8), x: x, y: y, side: side, color: color)
            }

            func image() throws -> CGImage {
                let generator = try #require(CIFilter(name: "CIQRCodeGenerator"))
                generator.setValue(content, forKey: "inputMessage")
                let tint = try #require(CIFilter(name: "CIFalseColor"))
                tint.setValue(generator.outputImage, forKey: "inputImage")
                tint.setValue(color, forKey: "inputColor0")
                tint.setValue(CIColor.clear, forKey: "inputColor1")
                let output = try #require(tint.outputImage)
                return try #require(CIContext().createCGImage(output, from: output.extent))
            }
        }

        private func flow(
            _ read: @escaping (ClipboardItem) async throws -> [String] = ClipboardTextWorker.qrCodes(in:)
        ) -> ClipboardQRCodeCopy {
            ClipboardQRCodeCopy(
                pasteboard: board, read: read,
                reportUnavailable: { [unowned self] in unavailable.append($0.id) },
                showMessage: { [unowned self] message, _ in messages.append(message) })
        }

        private func expectNothingCopied(
            _ expected: [String], sourceLocation: SourceLocation = #_sourceLocation
        ) {
            #expect(board.string(forType: .string) == "earlier copy", sourceLocation: sourceLocation)
            #expect(messages == expected, sourceLocation: sourceLocation)
        }

        private func image(
            width: Int, height: Int, _ codes: [Code], background: CGColor = .white
        ) throws -> ClipboardItem {
            let url = try write(width: width, height: height, codes, background: background)
            return ClipboardItem(imagePath: url.path, sourceBundleID: nil)
        }

        private func write(
            width: Int, height: Int, _ codes: [Code], background: CGColor = .white
        ) throws -> URL {
            let context = try #require(
                CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(background)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.interpolationQuality = .none
            for code in codes {
                let bottom = height - code.y - code.side
                context.draw(
                    try code.image(), in: CGRect(x: code.x, y: bottom, width: code.side, height: code.side))
            }
            let url = scratch.url.appending(path: "\(UUID()).png")
            let destination = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
            try #require(CGImageDestinationFinalize(destination))
            return url
        }
    }
}
