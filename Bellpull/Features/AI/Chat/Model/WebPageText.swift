import Foundation

/// A web page as an attachment: its address, then its text with the layout's blank space taken out.
enum WebPageText {
    /// Nil for a page with no text.
    static func document(title: String, url: String, text: String) -> AIDocument? {
        let text = tidied(text)
        guard !text.isEmpty else { return nil }
        return AIDocument(
            data: Data("\(url)\n\n\(text)".utf8), mimeType: AIAttachmentPolicy.webPageMIMEType,
            name: name(title: title, url: url))
    }

    /// Menus and columns leave long runs of blank lines, which cost tokens and say nothing.
    private static func tidied(_ text: String) -> String {
        var lines: [Substring] = []
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let end = line.lastIndex { !$0.isWhitespace }
            let kept = end.map { line[...$0] } ?? ""
            if kept.isEmpty, lines.last?.isEmpty != false { continue }
            lines.append(kept)
        }
        if lines.last?.isEmpty == true { lines.removeLast() }
        return String(lines.joined(separator: "\n").drop(while: \.isWhitespace))
    }

    private static func name(title: String, url: String) -> String {
        let line = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = AIAttachmentPolicy.sanitized(name: line)
        guard name.isEmpty else { return name }
        let host = URL(string: url)?.host(percentEncoded: false) ?? ""
        return AIAttachmentPolicy.sanitized(name: host.isEmpty ? url : host)
    }
}
