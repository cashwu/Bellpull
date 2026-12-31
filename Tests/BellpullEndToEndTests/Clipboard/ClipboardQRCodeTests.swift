import AppKit
import CoreImage
import SQLite3
import Testing
import UniformTypeIdentifiers
import XCUIAutomation

extension DesktopTests {
    /// E11 of docs/superpowers/specs/2026-12-30-clipboard-qr-code.md.
    @MainActor
    @Suite("Copy Text from QR Code")
    struct ClipboardQRCodeTests {
        private static let content = "Cobalt receipt 7391"

        @Test(.enabled(if: EndToEnd.testClipboard, "Copying needs an empty Mac clipboard."))
        func theContentJoinsTheHistory() async throws {
            // swiftlint:disable:next test_shared_pasteboard
            let board = NSPasteboard.general
            try #require(board.types?.isEmpty != false, "Copying requires an empty clipboard.")
            defer { if board.string(forType: .string) == Self.content { board.clearContents() } }
            try await run(encoding: Self.content) { desktop in
                try desktop.action("Copy Text from QR Code")
                try desktop.search("clipboard").requireGone()
                try desktop.app.staticTexts["Copied text from 1 QR code"].requireVisible()
                #expect(board.string(forType: .string) == Self.content)
                try await desktop.reopen(url: URL(string: "tinycast-dev-e2e://command/clipboard-history"))
                try desktop.app.scrollViews.firstMatch.staticTexts[Self.content].requireVisible()
            }
        }

        @Test func anImageWithoutACodeLeavesTheClipboardAlone() async throws {
            // swiftlint:disable:next test_shared_pasteboard
            let board = NSPasteboard.general
            let before = board.changeCount
            try await run(encoding: nil) { desktop in
                try desktop.action("Copy Text from QR Code")
                try desktop.search("clipboard").requireGone()
                try desktop.app.staticTexts["No QR code found"].requireVisible()
                #expect(board.changeCount == before)
            }
        }

        /// Opens the history on an image, the only entry, holding `content` as a QR code.
        private func run(
            encoding content: String?, _ steps: @MainActor (Desktop) async throws -> Void
        ) async throws {
            try await EndToEnd.run(.expanded, preferences: ["clipboardEnabled": "YES"]) { desktop in
                desktop.app.terminate()
                let image = desktop.support.appending(path: "code.png")
                try write(content, to: image)
                try seedHistory(in: desktop.support, image: image)
                try desktop.relaunch()
                try desktop.launch("Clipboard History")
                try desktop.search("clipboard").requireText("")
                try await steps(desktop)
            }
        }

        private func write(_ content: String?, to url: URL) throws {
            var image = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 400, height: 400))
            if let content {
                let generator = try #require(CIFilter(name: "CIQRCodeGenerator"))
                generator.setValue(Data(content.utf8), forKey: "inputMessage")
                let code = try #require(generator.outputImage).samplingNearest()
                    .transformed(by: CGAffineTransform(scaleX: 8, y: 8))
                    .transformed(by: CGAffineTransform(translationX: 80, y: 80))
                image = code.composited(over: image)
            }
            let drawn = try #require(CIContext().createCGImage(image, from: image.extent))
            let destination = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, drawn, nil)
            try #require(CGImageDestinationFinalize(destination))
        }

        private func seedHistory(in support: URL, image: URL) throws {
            let file = support.appending(path: "clipboard.sqlite3")
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            try #require(sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            let insert = """
                INSERT INTO items (id, kind, image_path, created_at) VALUES
                    ('\(UUID())', 'image', '\(image.path)', unixepoch() - 1)
                """
            try #require(sqlite3_exec(database, insert, nil, nil, nil) == SQLITE_OK)
        }
    }
}
