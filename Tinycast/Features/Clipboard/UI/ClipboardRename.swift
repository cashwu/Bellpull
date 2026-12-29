import Foundation

/// Rename Entry, from its Actions row to the renamed row under the selection.
@MainActor
struct ClipboardRename {
    let store: ClipboardStore
    let palette: PaletteState
    /// Takes the current name, empty when there is none; nil when cancelled.
    let ask: (String) async -> String?
    let showFailure: (String) -> Void

    func menuItem(for item: ClipboardItem) -> PopoverMenuItem {
        PopoverMenuItem(
            title: String(localized: "Rename Entry"), systemImage: "character.cursor.ibeam",
            startsSection: item.kind != .text, shortcut: "⌥⌘E"
        ) {
            Task { await rename(item) }
        }
    }

    func rename(_ item: ClipboardItem) async {
        let current = store.names[item.id]
        guard let typed = await ask(current ?? "") else { return }
        let name = ClipboardNames.normalized(typed)
        guard name != current else { return }
        guard store.setName(name, for: item) else {
            return showFailure(String(localized: "Couldn’t save the entry’s name"))
        }
        guard palette.mode == .clipboard else { return }
        if store.rowIndex(of: item, in: palette.query, filter: palette.clipboardFilter) == nil {
            palette.query = ""
            store.keepListed(item)
        }
        palette.selectClip(item, in: store)
        palette.preserveSelection()
        palette.followToken = UUID()
    }
}
