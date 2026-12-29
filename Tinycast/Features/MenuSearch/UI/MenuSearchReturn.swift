import Foundation

/// Finds the item just run again when its screen comes back, as running it can move its row.
@MainActor
struct MenuSearchReturn {
    private let key: String
    private let query: String
    /// A screen opened fresh lands on its first row instead.
    private let resetToken: UUID

    init(key: String, palette: PaletteState) {
        self.key = key
        query = palette.query
        resetToken = palette.resetToken
    }

    func restoreSelection(in session: MenuSearchSession, palette: PaletteState) {
        guard palette.mode == .menuSearch, palette.resetToken == resetToken, palette.query == query,
            let index = session.index(ofKey: key)
        else { return }
        palette.selection = index
        palette.followToken = UUID()
    }
}
