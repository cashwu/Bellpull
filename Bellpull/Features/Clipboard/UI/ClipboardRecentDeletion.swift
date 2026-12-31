import Foundation

/// Delete Recent Entries, from its Actions row to the rows leaving history.
@MainActor
struct ClipboardRecentDeletion {
    let store: ClipboardStore
    /// Reads a copy the poller has not seen yet, so it is deleted rather than recorded afterwards.
    let recordPendingCopy: () -> Void
    let confirm: (ClipboardRecentSpan) async -> Bool
    let onDeleted: () -> Void
    var now: () -> Date = Date.init

    var menuItem: PopoverMenuItem {
        let title = String(localized: "Delete Recent Entries…")
        return PopoverMenuItem(
            title: title, icon: .symbol("trash"), isDestructive: true,
            submenu: .init(
                id: "delete-recent",
                content: PopoverMenuContent(
                    header: title,
                    items: ClipboardRecentSpan.allCases.map { span in
                        PopoverMenuItem(title: span.title, systemImage: "clock", isDestructive: true) {
                            Task { await delete(span) }
                        }
                    })))
    }

    func delete(_ span: ClipboardRecentSpan) async {
        // Measured from the choice, so a dialog left open does not let its oldest entry slip out.
        let cutoff = now().addingTimeInterval(-span.duration)
        let wasOpen = store.isOpen
        guard await confirm(span) else { return }
        recordPendingCopy()
        // History can be switched off while the dialog is up; what it kept is still deleted.
        // Closed all along means a file that would not open: its history lives in memory alone.
        let reopens = wasOpen && !store.isOpen
        if reopens { store.open() }
        store.deleteUnpinned(since: cutoff)
        if reopens { store.close() }
        onDeleted()
    }
}
