import Foundation

/// Selected or copied text as an attachment, unchanged and named by its own first words.
enum SelectedTextAttachment {
    /// Stands in the text for a picture among it.
    private static let picture: Character = "\u{FFFC}"

    static func document(
        _ text: String, mimeType: String = AIAttachmentPolicy.selectedTextMIMEType
    ) -> AIDocument {
        AIDocument(data: Data(text.utf8), mimeType: mimeType, name: name(for: text))
    }

    /// Empty when nothing in the text can be seen.
    /// Cleaned before it is chosen: a web page's blank line can hold characters no one sees.
    static func name(for text: String) -> String {
        let names = text.split(whereSeparator: \.isNewline).lazy.map { line in
            AIAttachmentPolicy.sanitized(
                name: line.split { $0.isWhitespace || $0 == Self.picture }.joined(separator: " ")
            ).trimmingCharacters(in: .whitespaces)
        }
        return names.first { !$0.isEmpty } ?? ""
    }
}
