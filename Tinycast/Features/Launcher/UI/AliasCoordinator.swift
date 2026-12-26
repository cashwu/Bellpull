import Foundation

/// Edits a launcher row's alias from its ⌘K menu.
@MainActor
final class AliasCoordinator {
    private let aliases: AliasStore
    private let appIndex: AppIndex
    private let visibility: VisibilityStore
    private let askAlias: (_ name: String, _ current: String) async -> String?

    init(
        aliases: AliasStore, appIndex: AppIndex, visibility: VisibilityStore,
        askAlias: @escaping (_ name: String, _ current: String) async -> String?
    ) {
        self.aliases = aliases
        self.appIndex = appIndex
        self.visibility = visibility
        self.askAlias = askAlias
    }

    /// The action's title, nil for a row no alias can reach.
    func actionTitle(for entry: AppEntry) -> String? {
        guard canHaveAlias(entry) else { return nil }
        return aliases.alias(for: entry.preferenceKey) == nil
            ? String(localized: "Add Alias…") : String(localized: "Edit Alias…")
    }

    /// Whether the alias changed.
    func editAlias(of entry: AppEntry) async -> Bool {
        let key = entry.preferenceKey
        let opened = aliases.alias(for: key) ?? ""
        guard let typed = await askAlias(entry.name, opened) else { return false }
        let alias = Self.tidied(typed)
        // Unchanged text must not undo an alias that synced in while the dialog was up.
        guard typed != opened, alias != opened, canHaveAlias(entry) else { return false }
        let previous = aliases.alias(for: key)
        aliases.setAlias(alias, for: key)
        return aliases.alias(for: key) != previous
    }

    /// Matched by key, not ID: any copy of an app keeps the alias they share reachable.
    private func canHaveAlias(_ entry: AppEntry) -> Bool {
        entry.kind != .meeting && visibility.isVisible(entry)
            && appIndex.apps.contains { $0.preferenceKey == entry.preferenceKey }
    }

    /// Line breaks collapse as they do in the search field, or the alias could never match a query.
    private static func tidied(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
