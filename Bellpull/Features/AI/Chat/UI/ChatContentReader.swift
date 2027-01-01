import Foundation

/// Turns what was found into what a composer stages; files are read off-main.
@MainActor
struct ChatContentReader {
    var note: (NoteID) async -> Result<NoteContents, NotesRepository.Failure>

    func read(_ content: ChatContent) async -> ChatAttachmentReader.Outcome {
        switch content {
        case .screenshot(let image):
            return await Self.picture(
                at: image.url, name: image.url.lastPathComponent, missing: .fileMissing)
        case .note(let id):
            guard case .success(let note) = await note(id) else { return .failed(.unreadable) }
            return Self.text(note.source) {
                AIDocument(data: $0, mimeType: "text/plain", name: note.fileName)
            }
        case .clip(let item): return await Self.read(item)
        }
    }

    private static func read(_ item: ClipboardItem) async -> ChatAttachmentReader.Outcome {
        switch item.kind {
        case .text:
            let copied = item.text ?? ""
            return text(copied) { _ in
                SelectedTextAttachment.document(copied, mimeType: AIAttachmentPolicy.clipboardTextMIMEType)
            }
        case .image:
            guard let path = item.imagePath else { return .failed(.imageMissing) }
            return await picture(
                at: URL(filePath: path), name: String(localized: "Image"), missing: .imageMissing)
        case .file:
            guard let path = item.filePath else { return .failed(.fileMissing) }
            return await offMain {
                guard FileManager.default.fileExists(atPath: path) else { return .failed(.fileMissing) }
                return ChatAttachmentReader.read(URL(filePath: path))
            }
        }
    }

    private static func text(
        _ text: String, as document: (Data) -> AIDocument
    ) -> ChatAttachmentReader.Outcome {
        let limit = AIAttachmentBudget.maxSelectedTextBytes
        guard text.utf8.count <= limit else { return .failed(.contentTooLong(limit: limit)) }
        guard !SelectedTextAttachment.name(for: text).isEmpty else { return .failed(.emptyContent) }
        let document = document(Data(text.utf8))
        return .staged(.init(payload: .document(document), name: document.name, preview: nil))
    }

    /// However large the file: what is attached is the smaller copy.
    private static func picture(
        at url: URL, name: String, missing: ChatAttachmentRefusal
    ) async -> ChatAttachmentReader.Outcome {
        await offMain {
            guard FileManager.default.fileExists(atPath: url.path) else { return .failed(missing) }
            guard let data = try? Data(contentsOf: url),
                case .staged(let item) = ChatAttachmentReader.image(data)
            else { return .failed(.unreadable) }
            return .staged(.init(payload: item.payload, name: name, preview: item.preview))
        }
    }

    private static func offMain(
        _ work: @escaping @Sendable () -> ChatAttachmentReader.Outcome
    ) async -> ChatAttachmentReader.Outcome {
        await Task.detached(priority: .userInitiated, operation: work).value
    }
}

extension NoteContents {
    /// Short enough that the model still sees the extension.
    fileprivate var fileName: String {
        let named = AIAttachmentPolicy.sanitized(name: title).trimmingCharacters(in: .whitespaces)
        let title = named.isEmpty ? SelectedTextAttachment.name(for: source) : named
        return title.prefix(AIAttachmentPolicy.maxNameLength - 3) + ".md"
    }
}
