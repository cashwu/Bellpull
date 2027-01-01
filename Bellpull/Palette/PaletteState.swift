import FileIndexing
import Foundation

/// A screen to return to, held with enough state that going back looks like never having left.
struct PaletteFrame: Equatable {
    let mode: PaletteMode
    var query: String
    let selection: Int
    var launcherRowID: String?
    /// A form's caret or selection; nil when no text field had the keyboard.
    var fieldSelection: NSRange?
}

/// What a form reopened from Clipboard History still owes its text field, once that has focus.
struct FormReturn: Equatable {
    let selection: NSRange
    /// The pasteboard's `changeCount` to paste, nil to only put the caret back.
    let pasting: Int?
}

@MainActor
@Observable
final class PaletteState {
    #if DEBUG
        let hello = HelloSession()
    #endif

    var mode: PaletteMode = .launcher {
        didSet {
            #if DEBUG
                if mode != .launcher { hello.stop() }
            #endif
            restoredRow = nil
            chatPick = nil
            screenVisit = UUID()
        }
    }
    /// Another every time a screen is opened, returned to or closed with the palette.
    @ObservationIgnored private(set) var screenVisit = UUID()
    /// The screens below `mode`, innermost last: a summon starts a new one, navigating pushes on.
    private(set) var backStack: [PaletteFrame] = []
    var query: String = "" {
        didSet {
            restoredRow = nil
            if oldValue != query {
                #if DEBUG
                    hello.stop()
                #endif
                queryGeneration &+= 1
            }
        }
    }
    private(set) var queryGeneration: UInt64 = 0
    /// Set while the screen is open only to choose something for a chat; leaving the screen ends it.
    private(set) var chatPick: UUID?
    @ObservationIgnored var launchingEntryID: String?
    /// Set on returning to a form; the panel settles it, and leaving the form drops it.
    @ObservationIgnored private(set) var formReturn: FormReturn?
    @ObservationIgnored private var restoredRow: (index: Int, launcherRowID: String?)?
    var restoredSelection: Int? { restoredRow?.index }
    var selection: Int = 0
    var selectedWidget: LauncherWidget?
    /// True while an IME holds marked text, which leaves `query` empty. The panel publishes it.
    var isComposing = false
    var clipboardFilter: ClipboardFilter = .all {
        didSet { if oldValue != clipboardFilter { restoredRow = nil } }
    }
    var fileSearchFilter: FileSearchFilter = .all
    var emojiCategoryFilter: EmojiCategoryFilter = .all
    /// Nil means the configured default; zoom only overrides it for this picker session.
    var emojiGridColumnsOverride: EmojiGridColumns?
    /// Ordering out leaves the SwiftUI tree mounted, so a media preview needs this to stop playing.
    private(set) var isVisible = false
    /// A launcher reset while hidden has no selection to preserve on the next show.
    private(set) var isPoppedToRoot = false
    /// Changes every time the palette is shown so the search field can re-focus.
    var focusToken = UUID()
    /// Bumped when a screen opens fresh, so its list lands again even when nothing else changed.
    var resetToken = UUID()
    /// Bumped when an action reorders the list, so the highlight scrolls back into view.
    var followToken = UUID()
    /// Bumped when an action rewrites the query, so the field lands with the caret after it.
    private(set) var queryRewriteToken = UUID()
    /// A chord a form's focused AppKit field would otherwise swallow, handed over by the panel.
    enum FormChord {
        case actions
        case discard
    }
    private(set) var formChord: FormChord?
    private(set) var formChordToken = UUID()
    /// AppKit binds ⌘. to `cancelOperation:`, so the field editor eats it before `onKeyPress`.
    private(set) var pinChordToken = UUID()
    /// Bumped when AppKit resolves ⌘1…⌘0 to a slot index from the physical number row.
    private(set) var favoriteSlotToken = UUID()
    private(set) var favoriteSlotIndex: Int?
    /// Bumped for ⌘0 / ⌘+ / ⌘-, which the panel claims before the field editor can.
    private(set) var emojiGridZoomToken = UUID()
    private(set) var emojiGridZoom: EmojiGridZoom?
    var forceExpanded = false
    /// The paste target, mirrored on every show; `prepare` resets the screen, not this.
    var pasteTarget: PasteTarget?
    /// Values typed into a row's inline argument fields, keyed by `argumentKey`.
    var commandArguments: [String: String] = [:]
    /// Set when the palette opens to fill one row's fields; the header focuses the first empty one.
    var pendingArgumentEntryID: String?
    /// The row a shortcut opened root search onto, listed alone while the query is its name.
    var argumentEntryID: String?
    /// True once ⌘ has been *held*, which numbers the favorite rows. The panel is the only writer.
    private(set) var commandHeld = false
    /// A chord is a tap, so the numbering waits out the tap before it claims the trailing labels.
    @ObservationIgnored private var commandHoldTask: Task<Void, Never>?
    /// Set by a chord: the numbering stays hidden until ⌘ is let go.
    @ObservationIgnored private var commandChorded = false
    /// True while a form fills the screen: the search field is hidden and the fields own the keys.
    var showsForm: Bool { mode.isNativeEditor }
    /// True while a form field owns the keyboard, so the palette's own text keys stay out of it.
    private(set) var isEditingField = false
    /// True while a control inside a Raycast form has a list open, which owns the arrows and ↵ whole.
    private(set) var isControlListOpen = false
    /// Bumped when a press lands outside an open control list, which is how the list learns of it.
    private(set) var controlListDismissToken = UUID()
    /// True only once the pointer has moved of its own accord; untracked, so it never re-renders.
    @ObservationIgnored private(set) var hoverHighlightArmed = false
    /// Bumped when the highlight drops, so a lit row clears even though the pointer never left it.
    private(set) var hoverDisarmToken = UUID()
    /// Where the pointer stood when the list last moved on its own; movement is measured from here.
    @ObservationIgnored private var hoverAnchor: CGPoint = .zero
    /// True while a palette menu is open. See docs/features/palette.md#menu-open-input-freeze.
    @ObservationIgnored var menuOpen = false { didSet { onMenuOpenChanged?(menuOpen) } }
    var menuQuery = ""
    /// Fired when `menuOpen` flips, so the panel can hide the caret without a focus swap.
    @ObservationIgnored var onMenuOpenChanged: ((Bool) -> Void)?
    /// A fresh presentation resets a long popover to the row it opens with.
    private(set) var menuPresentationToken = UUID()

    func noteVisible(_ visible: Bool) {
        #if DEBUG
            if !visible { hello.stop() }
        #endif
        isVisible = visible
        if visible {
            isPoppedToRoot = false
        } else {
            endChatPick()
            screenVisit = UUID()
            forgetFormUnderneath()
            formReturn = nil
        }
    }

    /// Reopened in time, a query is selected to be typed over; a form's field holds text to keep.
    var selectsTextOnReopen: Bool { !mode.isNativeEditor }

    var canGoBack: Bool { !backStack.isEmpty }

    func clampedSelection(rowCount: Int) -> Int {
        rowCount == 0 ? 0 : min(max(selection, 0), rowCount - 1)
    }

    func prepare(mode: PaletteMode) {
        isPoppedToRoot = !isVisible && mode == .launcher
        selectedWidget = nil
        backStack.removeAll()
        replace(mode: mode)
    }

    /// A disabled screen can also be underneath a second command opened by shortcut.
    func removeScreen(_ mode: PaletteMode) {
        if self.mode == mode {
            prepare(mode: .launcher)
        } else {
            backStack.removeAll { $0.mode == mode }
        }
    }

    /// Swap the screen in place, leaving whatever it was opened over still behind it.
    func replace(mode: PaletteMode) {
        openScreen(mode)
        resetToken = UUID()
    }

    /// Only Clipboard History keeps a form underneath; any other screen replaces it.
    func push(mode: PaletteMode, fieldSelection: NSRange? = nil) {
        endChatPick()
        forgetFormUnderneath()
        if !self.mode.isNativeEditor || mode == .clipboard {
            backStack.append(
                PaletteFrame(
                    mode: self.mode, query: query, selection: selection,
                    launcherRowID: self.mode == .launcher ? launchingEntryID : nil,
                    fieldSelection: fieldSelection))
        }
        replace(mode: mode)
    }

    /// True on Clipboard History opened over a form, where a paste goes into that form.
    var returnsToForm: Bool { mode == .clipboard && backStack.last?.mode.isNativeEditor == true }

    /// Whether the form underneath was left with a text field to paste into.
    var formTakesPaste: Bool { returnsToForm && backStack.last?.fieldSelection != nil }

    /// Back to the form, which pastes the pasteboard once its field has focus; nil pastes nothing.
    @discardableResult
    func popToForm(pasting changeCount: Int?) -> Bool {
        guard returnsToForm, pop() else { return false }
        if let formReturn {
            self.formReturn = FormReturn(selection: formReturn.selection, pasting: changeCount)
        }
        return true
    }

    func finishFormReturn() {
        formReturn = nil
    }

    /// The screen just opened is for choosing something for a chat.
    func beginChatPick() -> UUID {
        let pick = UUID()
        chatPick = pick
        return pick
    }

    /// Back to Quick AI if the pick began there; the AI Chat window's leaves nothing behind it.
    @discardableResult
    func endChatPick() -> Bool {
        guard chatPick != nil else { return false }
        if !pop() { prepare(mode: .launcher) }
        return true
    }

    private func forgetFormUnderneath() {
        if returnsToForm { backStack.removeLast() }
    }

    func pop(preservingSelection: Bool = false) -> Bool {
        guard let frame = backStack.popLast() else { return false }
        let wasPicking = chatPick != nil
        openScreen(frame.mode)
        query = frame.query
        // The line may be half a question, so typing goes on after it instead of over it.
        if wasPicking { queryRewriteToken = UUID() }
        selection = frame.selection
        formReturn = frame.fieldSelection.map { FormReturn(selection: $0, pasting: nil) }
        if preservingSelection || frame.mode == .launcher {
            restoredRow = (selection, frame.launcherRowID)
        }
        // Not `resetToken`: landing the list again would throw away the selection restored here.
        followToken = UUID()
        return true
    }

    /// What is typed on a screen, showing or a step behind; nil once the palette has left it.
    func query(of mode: PaletteMode) -> String? {
        self.mode == mode ? query : backStack.last { $0.mode == mode }?.query
    }

    /// What was typed on a screen no longer applies, whether it is showing or a step behind.
    func clearQuery(of mode: PaletteMode) {
        if self.mode == mode { query = "" }
        backStack = backStack.map {
            guard $0.mode == mode else { return $0 }
            var frame = $0
            frame.query = ""
            return frame
        }
    }

    /// Tab's step deeper into the ring: the screen crossed from is the step back, query and all.
    func pushCarryingQuery(mode: PaletteMode) {
        forgetFormUnderneath()
        backStack.append(PaletteFrame(mode: self.mode, query: query, selection: selection))
        self.mode = mode
    }

    /// The search field is one line, so pasted line breaks become spaces; true when it rewrote.
    func collapseQueryLineBreaks() -> Bool {
        guard query.contains(where: \.isNewline) else { return false }
        query = query.split(whereSeparator: \.isNewline).joined(separator: " ")
        return true
    }

    /// Tab closing the ring on the launcher, which is its root: nothing is left behind it.
    func resetNavigation() {
        backStack.removeAll()
    }

    private func openScreen(_ mode: PaletteMode) {
        self.mode = mode
        formReturn = nil
        query = ""
        selection = 0
        isComposing = false
        isEditingField = false
        isControlListOpen = false
        commandArguments = [:]
        pendingArgumentEntryID = nil
        argumentEntryID = nil
        clipboardFilter = .all
        fileSearchFilter = .all
        emojiCategoryFilter = .all
        emojiGridColumnsOverride = nil
        forceExpanded = false
        dropHoverHighlight()
        menuOpen = false
        menuQuery = ""
        focusToken = UUID()
    }

    /// Long enough that ⌘↵ or ⌘K never flashes the numbering, short enough to feel like a reveal.
    private static let commandHoldDelay = Duration.milliseconds(400)

    /// U+0001 can't appear in an entry id or an argument name, so the halves stay unambiguous.
    nonisolated static func argumentKey(_ entryID: String, _ name: String) -> String {
        entryID + "\u{1}" + name
    }

    func notePinChord() {
        pinChordToken = UUID()
    }

    func noteFormChord(_ chord: FormChord) {
        formChord = chord
        formChordToken = UUID()
    }

    func noteMenuPresentation() {
        menuPresentationToken = UUID()
    }

    func rewriteQuery(_ text: String) {
        query = text
        queryRewriteToken = UUID()
    }

    func preserveSelection() {
        restoredRow = (selection, nil)
    }

    func restoredLauncherSelection<Row: Identifiable>(in rows: [Row]) -> Int? where Row.ID == String {
        guard let id = restoredRow?.launcherRowID else { return restoredSelection }
        return rows.firstIndex { $0.id == id }
    }

    func noteFavoriteSlot(_ index: Int) {
        favoriteSlotIndex = index
        favoriteSlotToken = UUID()
    }

    func noteEmojiGridZoom(_ zoom: EmojiGridZoom) {
        emojiGridZoom = zoom
        emojiGridZoomToken = UUID()
    }

    func noteCommandHeld(_ held: Bool) {
        commandHoldTask?.cancel()
        commandHoldTask = nil
        guard held else {
            commandHeld = false
            commandChorded = false
            return
        }
        guard !commandHeld, !commandChorded else { return }
        commandHoldTask = Task { [weak self] in
            try? await Task.sleep(for: Self.commandHoldDelay)
            guard !Task.isCancelled else { return }
            self?.commandHeld = true
        }
    }

    /// A chord's own work, such as Settings starting up, can outlast the hold delay.
    func noteCommandChord() {
        commandHoldTask?.cancel()
        commandHoldTask = nil
        commandChorded = true
        commandHeld = false
    }

    func noteEditingField(_ editing: Bool) {
        guard editing != isEditingField else { return }
        isEditingField = editing
    }

    /// Set by a control whose own list is up; the palette leaves every navigation key to it.
    func noteControlListOpen(_ open: Bool) {
        guard open != isControlListOpen else { return }
        isControlListOpen = open
    }

    func dismissControlList() {
        guard isControlListOpen else { return }
        controlListDismissToken = UUID()
    }

    func notePointerMoved(to location: CGPoint) {
        guard !hoverHighlightArmed, HoverArming.isDeliberate(location, from: hoverAnchor) else {
            return
        }
        hoverHighlightArmed = true
    }

    /// Movement is measured from where the pointer stands now: drift is not a new choice.
    func disarmHoverHighlight(pointerAt location: CGPoint) {
        hoverAnchor = location
        dropHoverHighlight()
    }

    private func dropHoverHighlight() {
        guard hoverHighlightArmed else { return }
        hoverHighlightArmed = false
        hoverDisarmToken = UUID()
    }
}
