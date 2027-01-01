import Foundation

/// Clipboard History's side of a chat: asking about an entry, or choosing one for a chat that picks.
@MainActor
struct ClipboardChatActions {
    let isEnabled: Bool
    let palette: PaletteState
    let ask: (ClipboardItem) -> Void
    let attach: (ClipboardItem) -> Void

    var isPicking: Bool { palette.chatPick != nil }

    /// Nil over a form too: that history is there to fill the form in.
    func askItem(for item: ClipboardItem) -> PopoverMenuItem? {
        guard isEnabled, !isPicking, !palette.returnsToForm else { return nil }
        return .askAI { ask(item) }
    }

    /// The menu's first row, in place of those that paste and copy.
    func attachItem(for item: ClipboardItem) -> PopoverMenuItem? {
        isPicking ? .attachToChat { attach(item) } : nil
    }

    /// While a chat picks, a chord that pastes or copies is taken from the entry: ↵ attaches it, and
    /// the others do nothing.
    func claims(_ item: ClipboardItem, attaches: Bool = false) -> Bool {
        guard isPicking else { return false }
        if attaches { attach(item) }
        return true
    }
}
