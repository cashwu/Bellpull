import SwiftUI

@MainActor
@Observable
final class SnippetEditorSession: EditorSession {
    enum Field: CaseIterable, Hashable {
        case template, name, keyword, enabled, confirmation
    }

    let form = PaletteMode.snippetEditor
    /// The file as this draft last matched it, whose revision a save is checked against.
    private(set) var record: StoredSnippet?
    var name: String
    var keyword: String
    var text: String
    var isEnabled: Bool
    var showsConfirmation: Bool
    var selection: TextSelection?
    var focusedField: Field = .template
    var saveState = EditorSaveState.idle
    /// Set when the saved snippet changed after this draft was started.
    private(set) var changeNotice: String?
    @ObservationIgnored private var opened: Snippet?

    init(record: StoredSnippet?) {
        self.record = record
        let snippet = record?.snippet
        name = snippet?.name ?? ""
        keyword = snippet?.keyword ?? ""
        text = snippet?.text ?? ""
        isEnabled = snippet?.isEnabled ?? true
        showsConfirmation = snippet?.showsConfirmation ?? false
        opened = content
    }

    /// A new snippet already filled in; those values are what it opened with.
    convenience init(name: String, text: String, keyword: String) {
        self.init(record: nil)
        self.name = name
        self.text = text
        self.keyword = keyword
        opened = content
    }

    private var content: Snippet {
        Snippet(
            name: name, text: text, keyword: keyword, isEnabled: isEnabled,
            showsConfirmation: showsConfirmation)
    }

    var itemID: String? { record?.id }
    var draftName: String { name }
    var isModified: Bool { content != opened }
    var isSaving: Bool { saveState == .saving }
    var errorMessage: String? { saveState.errorMessage }

    /// Pinning rewrites the file but isn't on the form, so it alone never blocks the save.
    func noteSaved(_ current: StoredSnippet?) {
        guard !isSaving else { return }
        guard let record, let current else { return changeNotice = nil }
        var unpinned = (saved: record.snippet, current: current.snippet)
        unpinned.saved.isPinned = false
        unpinned.current.isPinned = false
        guard unpinned.saved == unpinned.current else {
            changeNotice = String(
                localized: "This snippet changed after you started the draft, so the draft can’t be saved.")
            return
        }
        self.record = current
        changeNotice = nil
    }

    var canSave: Bool {
        !isSaving && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var snippet: Snippet {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return Snippet(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines), text: text,
            keyword: keyword.isEmpty ? nil : keyword, isEnabled: isEnabled,
            showsConfirmation: showsConfirmation, isPinned: record?.snippet.isPinned ?? false)
    }

    func advanceFocus(backwards: Bool) {
        let fields = Field.allCases
        guard let index = fields.firstIndex(of: focusedField) else { return }
        focusedField = fields[(index + (backwards ? fields.count - 1 : 1)) % fields.count]
    }

    func insert(_ token: String) {
        let offset: Int
        if let selection, case .selection(let range) = selection.indices,
            range.lowerBound >= text.startIndex, range.upperBound <= text.endIndex
        {
            offset = text.distance(from: text.startIndex, to: range.lowerBound)
            text.replaceSubrange(range, with: token)
        } else {
            offset = text.count
            text += token
        }
        let caret = text.index(text.startIndex, offsetBy: offset + token.count)
        selection = TextSelection(range: caret..<caret)
        focusedField = .template
    }
}
