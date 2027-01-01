import Foundation

/// What the composer may do with a pasted file. Pure, so a suite pins it rather than a chat.
enum AIAttachmentPolicy {
    /// The verdict: how a file goes out, or that it cannot.
    enum Kind: Equatable, Sendable {
        case image
        case pdf
        case text
    }

    static let pdfMIMEType = "application/pdf"
    /// Bellpull's own, never on the wire: these tell an inlined web page, selection or copy from an inlined file.
    /// Saved with each chat, so the older ones keep the old name.
    static let webPageMIMEType = "text/x-tinycast-web-page"
    static let selectedTextMIMEType = "text/x-tinycast-selected-text"
    static let clipboardTextMIMEType = "text/x-bellpull-clipboard-text"

    static let maxNameLength = 64

    /// `newlines` is not a subset of `controlCharacters`: U+2028 would slip a forged header past.
    private static let unsafeInName = CharacterSet.controlCharacters.union(.newlines)

    /// Extensions, not `UTType`: installed apps declare types, so conformance differs per Mac.
    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "bmp"
    ]

    private static let textExtensions: Set<String> = [
        "txt", "md", "markdown", "csv", "tsv", "json", "jsonl", "yaml", "yml", "toml", "ini",
        "xml", "html", "css", "js", "jsx", "ts", "tsx", "swift", "m", "mm", "h", "c", "cc",
        "cpp", "hpp", "rs", "go", "rb", "py", "php", "java", "kt", "sh", "zsh", "bash", "sql",
        "log", "conf", "plist", "patch", "diff"
    ]

    private static let subtitleExtensions: Set<String> = ["srt", "vtt"]

    /// Nil for anything Bellpull will not attach, which the composer refuses by name.
    static func kind(forFileName name: String) -> Kind? {
        let ext = (name as NSString).pathExtension.lowercased()
        if imageExtensions.contains(ext) { return .image }
        if ext == "pdf" { return .pdf }
        if textExtensions.contains(ext) || subtitleExtensions.contains(ext) { return .text }
        return nil
    }

    static func isSubtitle(fileName name: String) -> Bool {
        subtitleExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// The most an inlined file may hold as it is on disk.
    static func maxTextBytes(forFileName name: String) -> Int {
        isSubtitle(fileName: name)
            ? AIAttachmentBudget.maxSubtitleBytes : AIAttachmentBudget.maxInlinedTextBytes
    }

    /// Only the PDF spelling reaches a transport; an inlined file's fence hint is its extension.
    static func mimeType(forFileName name: String) -> String {
        (name as NSString).pathExtension.lowercased() == "pdf" ? pdfMIMEType : "text/plain"
    }

    /// A fence long enough that a Markdown file holding its own fence cannot escape.
    static func prompt(text: String, documents: [AIDocument]) -> String {
        let inlined = documents.compactMap(block).joined(separator: "\n\n")
        guard !inlined.isEmpty else { return text }
        return text.isEmpty ? inlined : inlined + "\n\n" + text
    }

    private static func block(for document: AIDocument) -> String? {
        guard document.mimeType != pdfMIMEType,
            let contents = String(data: document.data, encoding: .utf8)
        else { return nil }
        let fence = String(repeating: "`", count: max(3, longestBacktickRun(in: contents) + 1))
        // An excerpt is named by its title or its words, where a dot starts no extension.
        let source = document.excerptSource
        let hint = source == nil ? (document.name as NSString).pathExtension.lowercased() : ""
        return """
            Attached \(source ?? "file"): \(sanitized(name: document.name))
            \(fence)\(hint)
            \(contents)
            \(fence)
            """
    }

    /// A file named `a\nAttached file: passwd` must not be able to forge a second header.
    static func sanitized(name: String) -> String {
        let cleaned = name.unicodeScalars
            .filter { !Self.unsafeInName.contains($0) }
        return String(String.UnicodeScalarView(cleaned)).prefix(maxNameLength).description
    }

    private static func longestBacktickRun(in text: String) -> Int {
        var longest = 0
        var run = 0
        for character in text {
            run = character == "`" ? run + 1 : 0
            longest = max(longest, run)
        }
        return longest
    }
}

extension AIDocument {
    var isWebPage: Bool { mimeType == AIAttachmentPolicy.webPageMIMEType }
    var isSelectedText: Bool { mimeType == AIAttachmentPolicy.selectedTextMIMEType }
    var isClipboardText: Bool { mimeType == AIAttachmentPolicy.clipboardTextMIMEType }

    /// What the model is told an inlined text is when it is no file; nil for a file.
    var excerptSource: String? {
        if isWebPage { return "web page" }
        if isSelectedText { return "selected text" }
        return isClipboardText ? "clipboard text" : nil
    }
}
