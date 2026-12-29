import Foundation

/// The Actions menu of an item that was run before; any other item has none.
@MainActor
enum MenuItemActionsMenu {
    static func content(
        for item: MenuSearchItem, in session: MenuSearchSession, palette: PaletteState,
        primaryTitle: String, activate: @escaping () -> Void
    ) -> PopoverMenuContent? {
        guard session.hasRanking(item) else { return nil }
        return PopoverMenuContent(
            header: item.title,
            items: [
                PopoverMenuItem(
                    title: primaryTitle, systemImage: "menubar.rectangle", shortcut: "↵", action: activate),
                PopoverMenuItem(
                    title: String(localized: "Reset Ranking"), systemImage: "arrow.counterclockwise"
                ) {
                    session.resetRanking(of: item)
                    // Reset can move the item; keep the highlight on the item whose action ran.
                    guard let index = session.filtered.firstIndex(of: item) else { return }
                    palette.selection = index
                    palette.followToken = UUID()
                }
            ])
    }
}
