import AppKit

/// Clipboard History's paste and copy while a palette form is waiting underneath it.
@MainActor
final class ClipboardFormPaste {
    private let store: ClipboardStore
    private let palette: PaletteState
    private let pasteboard: NSPasteboard
    private let closeQuickLook: @MainActor () -> Void
    private let reportUnavailable: @MainActor (ClipboardItem) -> Void
    private let reportFailedPaste: @MainActor (_ changeCount: Int) -> Void

    init(
        store: ClipboardStore,
        palette: PaletteState,
        pasteboard: NSPasteboard = .general,
        closeQuickLook: @escaping @MainActor () -> Void,
        reportUnavailable: @escaping @MainActor (ClipboardItem) -> Void,
        reportFailedPaste: @escaping @MainActor (_ changeCount: Int) -> Void
    ) {
        self.store = store
        self.palette = palette
        self.pasteboard = pasteboard
        self.closeQuickLook = closeQuickLook
        self.reportUnavailable = reportUnavailable
        self.reportFailedPaste = reportFailedPaste
    }

    func paste(_ item: ClipboardItem) {
        guard Paster.copy(item, store: store, to: pasteboard) else { return returnUnavailable(item) }
        returnPasting()
    }

    func pasteAsPlainText(_ item: ClipboardItem) {
        guard let text = item.plainText else { return }
        Paster.copyString(text, to: pasteboard)
        store.promote(item)
        returnPasting()
    }

    func copy(_ item: ClipboardItem) {
        guard Paster.copy(item, store: store, to: pasteboard) else { return returnUnavailable(item) }
        returnToForm()
    }

    private func returnPasting() {
        let count = pasteboard.changeCount
        let takesPaste = palette.formTakesPaste
        returnToForm(pasting: count)
        if !takesPaste { reportFailedPaste(count) }
    }

    private func returnUnavailable(_ item: ClipboardItem) {
        returnToForm()
        reportUnavailable(item)
    }

    /// Hiding the palette is what closes a preview elsewhere, and this path never hides it.
    private func returnToForm(pasting changeCount: Int? = nil) {
        closeQuickLook()
        palette.popToForm(pasting: changeCount)
    }
}
