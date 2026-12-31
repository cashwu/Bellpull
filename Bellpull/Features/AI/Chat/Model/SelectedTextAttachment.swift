import Foundation

/// Selected text as an attachment, unchanged and named by its own first words.
enum SelectedTextAttachment {
    /// Stands in the text for a picture among it.
    private static let picture: Character = "\u{FFFC}"

    static func document(_ text: String) -> AIDocument {
        AIDocument(
            data: Data(text.utf8), mimeType: AIAttachmentPolicy.selectedTextMIMEType, name: name(for: text))
    }

    /// Cleaned before it is chosen: a web page's blank line can hold characters no one sees.
    private static func name(for text: String) -> String {
        let names = text.split(whereSeparator: \.isNewline).lazy.map { line in
            AIAttachmentPolicy.sanitized(
                name: line.split { $0.isWhitespace || $0 == Self.picture }.joined(separator: " ")
            ).trimmingCharacters(in: .whitespaces)
        }
        return names.first { !$0.isEmpty } ?? ""
    }
}
