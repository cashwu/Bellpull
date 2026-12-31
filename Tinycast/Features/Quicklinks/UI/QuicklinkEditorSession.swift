import SwiftUI

@MainActor
@Observable
final class QuicklinkEditorSession: EditorSession {
    enum Field: CaseIterable, Hashable {
        case link, name, icon, application, rootSearch, pin
    }

    let form = PaletteMode.quicklinkEditor
    let original: Quicklink?
    let id: UUID
    var name: String
    var link: String
    var iconSymbol: String?
    var openWithBundleID: String?
    var showsInRootSearch: Bool
    var isPinned: Bool
    var selection: TextSelection?
    var focusedField: Field = .link
    var saveState = EditorSaveState.idle
    /// Set when the saved quicklink changed after this draft was started.
    private(set) var changeNotice: String?
    @ObservationIgnored private var opened: Quicklink?

    init(quicklink: Quicklink?) {
        original = quicklink
        id = quicklink?.id ?? UUID()
        name = quicklink?.name ?? ""
        link = quicklink?.link ?? ""
        iconSymbol = quicklink?.iconSymbol
        openWithBundleID = quicklink?.openWithBundleID
        showsInRootSearch = quicklink?.showsInRootSearch ?? true
        isPinned = quicklink?.isPinned ?? false
        opened = content
    }

    /// A new quicklink already filled in; those values are what it opened with.
    convenience init(name: String, link: String, openWithBundleID: String?) {
        self.init(quicklink: nil)
        self.name = name
        self.link = link
        self.openWithBundleID = openWithBundleID
        opened = content
    }

    private var content: Quicklink { draft(now: .distantPast) }

    var itemID: String? { original?.id.uuidString }
    var draftName: String { name }
    var isModified: Bool { content != opened }
    var errorMessage: String? { saveState.errorMessage }

    func noteSaved(_ current: Quicklink?) {
        guard let original, let current else { return changeNotice = nil }
        changeNotice =
            Self.formContent(of: current) == Self.formContent(of: original)
            ? nil
            : String(
                localized: "This item changed after you started the draft. Saving overwrites those changes.")
    }

    /// The form pins without a date and leaves `isEnabled` alone.
    private static func formContent(of quicklink: Quicklink) -> Quicklink {
        var content = quicklink
        content.isEnabled = true
        content.pinnedAt = quicklink.isPinned ? .distantPast : nil
        return content
    }

    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func draft(now: Date) -> Quicklink {
        Quicklink(
            id: id, name: name, link: link, openWithBundleID: openWithBundleID,
            iconSymbol: iconSymbol, isEnabled: original?.isEnabled ?? true,
            showsInRootSearch: showsInRootSearch,
            pinnedAt: isPinned ? (original?.pinnedAt ?? now) : nil,
            createdAt: original?.createdAt ?? now)
    }

    func advanceFocus(backwards: Bool) {
        let fields = Field.allCases
        let index = fields.firstIndex(of: focusedField) ?? 0
        focusedField = fields[(index + (backwards ? fields.count - 1 : 1)) % fields.count]
    }

    func insert(_ token: String) {
        let offset: Int
        if let selection, case .selection(let range) = selection.indices,
            range.lowerBound >= link.startIndex, range.upperBound <= link.endIndex
        {
            offset = link.distance(from: link.startIndex, to: range.lowerBound)
            link.replaceSubrange(range, with: token)
        } else {
            offset = link.count
            link += token
        }
        let caret = link.index(link.startIndex, offsetBy: offset + token.count)
        selection = TextSelection(range: caret..<caret)
        focusedField = .link
    }
}
