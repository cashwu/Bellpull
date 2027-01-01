import AppKit
import Testing

@testable import Bellpull

extension AISuite {
    /// What a clip, a screenshot or a note becomes in a chat. The example numbers are the design's.
    @MainActor
    @Suite("Chat Content Reader", .timeLimit(.minutes(1)))
    struct ChatContentReaderTests {
        private static let limit = 256 * 1_024
        private let scratch: ScratchDirectory

        init() throws { scratch = try ScratchDirectory("chat-content") }

        private func clip(
            _ kind: ClipboardItem.Kind, text: String? = nil, image: String? = nil
        ) -> ChatContent {
            .clip(
                ClipboardItem(
                    id: UUID(), kind: kind, text: text, imagePath: image, createdAt: .distantPast,
                    sourceBundleID: nil, pinnedAt: nil))
        }

        private func read(
            _ content: ChatContent, note: NoteContents = NoteContents(title: "", source: "")
        ) async -> ChatAttachmentReader.Outcome {
            await ChatContentReader(note: { _ in .success(note) }).read(content)
        }

        private func staged(
            _ content: ChatContent, note: NoteContents = NoteContents(title: "", source: "")
        ) async throws -> ChatAttachment {
            guard case .staged(let item) = await read(content, note: note) else {
                throw Unread()
            }
            return ChatAttachment(payload: item.payload, name: item.name, preview: item.preview)
        }

        private func refusal(
            _ content: ChatContent, note: NoteContents = NoteContents(title: "", source: "")
        ) async -> ChatAttachmentRefusal? {
            guard case .failed(let refusal) = await read(content, note: note) else { return nil }
            return refusal
        }

        private struct Unread: Error {}

        private func picture(_ name: String, width: Int, height: Int = 20) throws -> URL {
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                    bytesPerRow: 0, bitsPerPixel: 0))
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            return try file(name, data)
        }

        private func file(_ name: String, _ data: Data) throws -> URL {
            let url = scratch.url.appending(path: name)
            try data.write(to: url)
            return url
        }

        private func screenshot(_ url: URL) -> ChatContent {
            .screenshot(ScreenshotImage(url: url, createdAt: .distantPast, modifiedAt: .distantPast))
        }

        @Test("E1: copied text goes out unchanged and labelled as the clipboard's")
        func copiedText() async throws {
            let text = "\n  The sky  is blue.\n\tMore "
            let document = try #require(try await staged(clip(.text, text: text)).document)
            #expect(String(decoding: document.data, as: UTF8.self) == text)
            #expect(document.name == "The sky is blue.")
            #expect(
                AIAttachmentPolicy.prompt(text: "why", documents: [document])
                    == "Attached clipboard text: The sky is blue.\n```\n\(text)\n```\n\nwhy")
        }

        @Test("E2: a screenshot is made smaller and keeps its file's name")
        func aScreenshot() async throws {
            let item = try await staged(screenshot(picture("Shot 1.png", width: 3_136)))
            #expect(item.name == "Shot 1.png")
            #expect(NSBitmapImageRep(data: try #require(item.image).data)?.pixelsWide == 1_568)
            #expect(item.preview != nil)
        }

        @Test("R6: a picture's file may be over the limit its smaller copy has to meet")
        func aLargePicture() async throws {
            let url = try picture("large.png", width: 40)
            // What follows a PNG's end is not read, so this weighs more without another picture.
            var data = try Data(contentsOf: url)
            data.append(Data(count: AIAttachmentBudget.maxBytes))
            try data.write(to: url)
            #expect(try await staged(screenshot(url)).image != nil)
            #expect(try await staged(clip(.image, image: url.path)).image != nil)
        }

        @Test("E4: a copied picture, text file and subtitle file are read as attached ones are")
        func copiedPicturesAndFiles() async throws {
            let image = try await staged(clip(.image, image: picture("0A.png", width: 30).path))
            #expect(image.name == String(localized: "Image"))
            #expect(image.image != nil)

            let code = try await staged(clip(.file, text: file("a.swift", Data("let a = 1".utf8)).path))
            #expect(code.name == "a.swift")
            #expect(code.document.map { String(decoding: $0.data, as: UTF8.self) } == "let a = 1")

            let timed = "1\n00:00:01,000 --> 00:00:02,000\nHello\n"
            let subtitle = try await staged(clip(.file, text: file("a.srt", Data(timed.utf8)).path))
            #expect(subtitle.document.map { String(decoding: $0.data, as: UTF8.self) } == "Hello")
        }

        @Test("E3: a note is its Markdown in a file named by its title")
        func aNote() async throws {
            let note = NoteContents(title: "Plan", source: "# Plan\n\n- one")
            let document = try #require(
                try await staged(.note(NoteID(rawValue: "Plan.md")), note: note).document)
            #expect(
                AIAttachmentPolicy.prompt(text: "", documents: [document])
                    == "Attached file: Plan.md\n```md\n# Plan\n\n- one\n```")
        }

        @Test("R6: a title nobody can see gives way to the first line that shows")
        func anInvisibleTitle() async throws {
            let note = NoteContents(title: "\u{FEFF}", source: "\u{FEFF}\nHello")
            #expect(try await staged(.note(NoteID(rawValue: "Untitled.md")), note: note).name == "Hello.md")
        }

        @Test("R6: a long title leaves room for the extension")
        func aLongTitle() async throws {
            let note = NoteContents(title: String(repeating: "x", count: 100), source: "a")
            let name = try await staged(.note(NoteID(rawValue: "a.md")), note: note).name
            #expect(name == String(repeating: "x", count: 61) + ".md")
            #expect(AIAttachmentPolicy.sanitized(name: name) == name)
        }

        @Test("E6: 256 KB of text is taken, and not one byte more")
        func theLimit() async throws {
            let most = String(repeating: "a", count: Self.limit)
            #expect(try await staged(clip(.text, text: most)).document?.data.count == Self.limit)
            #expect(await refusal(clip(.text, text: most + "a")) == .contentTooLong(limit: Self.limit))
            let id = NoteID(rawValue: "a.md")
            #expect(
                try await staged(.note(id), note: NoteContents(title: "a", source: most)).document?.data.count
                    == Self.limit)
            #expect(
                await refusal(.note(id), note: NoteContents(title: "a", source: most + "a"))
                    == .contentTooLong(limit: Self.limit))
        }

        @Test("E7: what is gone, cannot be attached or has nothing in it says which")
        func whatCannotBeAttached() async throws {
            let gone = scratch.url.appending(path: "gone.png")
            #expect(await refusal(clip(.file, text: gone.path)) == .fileMissing)
            #expect(await refusal(screenshot(gone)) == .fileMissing)
            #expect(await refusal(clip(.image, image: gone.path)) == .imageMissing)
            #expect(await refusal(clip(.file, text: try file("a.zip", Data()).path)) == .unsupported("zip"))
            #expect(await refusal(screenshot(try file("bad.png", Data("no".utf8)))) == .unreadable)
            #expect(
                await refusal(
                    .note(NoteID(rawValue: "a.md")), note: NoteContents(title: "a", source: " \n\u{200B}"))
                    == .emptyContent)
            #expect(await refusal(clip(.text, text: "\u{FEFF} ")) == .emptyContent)
            let unread = ChatContentReader(note: { _ in .failure(.unreadable(gone)) })
            guard case .failed(.unreadable) = await unread.read(.note(NoteID(rawValue: "a.md"))) else {
                Issue.record("an unreadable note was attached")
                return
            }
        }

        @Test("R7: a folder or a file with no extension is explained in whole words")
        func noExtension() {
            #expect(!ChatAttachmentRefusal.unsupported("").message.contains(" . "))
        }

        @Test("E8: what a model has to read follows what was found")
        func whatItTakesToReadIt() {
            #expect(clip(.text, text: "a").kind == .text)
            #expect(clip(.image, image: "/a").kind == .image)
            #expect(clip(.file, text: "/a.PDF").kind == .pdf)
            #expect(clip(.file, text: "/a.jpg").kind == .image)
            #expect(clip(.file, text: "/a.zip").kind == nil)
            #expect(screenshot(URL(filePath: "/a.heif")).kind == .image)
            #expect(ChatContent.note(NoteID(rawValue: "a.md")).kind == .text)
        }
    }
}
