import Foundation

/// Something found elsewhere in Bellpull that a chat can be asked about.
enum ChatContent: Equatable, Sendable {
    case clip(ClipboardItem)
    case screenshot(ScreenshotImage)
    case note(NoteID)

    /// What a model must be able to read; nil for a file no chat takes.
    var kind: AIAttachmentPolicy.Kind? {
        switch self {
        case .screenshot: .image
        case .note: .text
        case .clip(let item):
            switch item.kind {
            case .text: .text
            case .image: .image
            case .file:
                item.filePath.flatMap {
                    AIAttachmentPolicy.kind(forFileName: ($0 as NSString).lastPathComponent)
                }
            }
        }
    }
}

/// Where a chat's attach menus can look for it, in the order they list them.
enum ChatContentSource: CaseIterable, Sendable {
    case clipboard, notes, screenshots
}
