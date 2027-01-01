import Foundation

extension PopoverMenuItem {
    /// On a list whose rows can be taken to a new chat.
    static func askAI(_ action: @escaping () -> Void) -> Self {
        PopoverMenuItem(
            title: String(localized: "Ask AI"), systemImage: PaletteMode.ai.systemImage, action: action)
    }

    /// On a list open to choose something for a chat.
    static func attachToChat(_ action: @escaping () -> Void) -> Self {
        PopoverMenuItem(title: attachToChatTitle, systemImage: "paperclip", shortcut: "↵", action: action)
    }

    static var attachToChatTitle: String { String(localized: "Attach to Chat") }
}

extension ChatContentSource {
    /// Those whose feature is on.
    @MainActor
    static func available(in settings: AppSettings) -> [Self] {
        allCases.filter {
            switch $0 {
            case .clipboard: settings.clipboardEnabled
            case .notes: settings.notesEnabled
            case .screenshots: settings.screenshotsEnabled
            }
        }
    }

    var title: String {
        switch self {
        case .clipboard: String(localized: "Clipboard History…")
        case .notes: String(localized: "Search Notes…")
        case .screenshots: String(localized: "Search Screenshots…")
        }
    }

    var symbol: String { picker.systemImage }

    /// The screen it is chosen on.
    var picker: PaletteMode {
        switch self {
        case .clipboard: .clipboard
        case .notes: .notePicker
        case .screenshots: .screenshots
        }
    }
}
