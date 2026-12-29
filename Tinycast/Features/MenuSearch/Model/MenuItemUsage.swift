import Foundation

/// What was run before, matched against one snapshot of one app's menus.
struct MenuItemUsage: Sendable {
    /// One finished activation, held apart because the snapshot is gone by the time it is recorded.
    struct Visit: Equatable, Sendable {
        let key: String
        /// Nil when the item was picked while browsing.
        let query: String?
    }

    static let none = MenuItemUsage(appID: nil, items: [], ranking: .init(visits: [:], now: .distantPast))
    static let frequentLimit = 5

    /// The most used items, best first.
    let frequent: [MenuSearchItem]
    private let keys: [MenuSearchItem.ID: String]
    /// Only the items used before, so an unused one costs a ranking pass one failed lookup.
    private let usages: [MenuSearchItem.ID: LauncherUsage]

    init(appID: String?, items: [MenuSearchItem], ranking: LauncherRankingStore.Snapshot) {
        guard let appID else {
            (frequent, keys, usages) = ([], [:], [:])
            return
        }
        let keys = Dictionary(
            items.map { ($0.id, Self.key(for: $0, appID: appID)) }, uniquingKeysWith: { first, _ in first })
        let usages = keys.compactMapValues { key -> LauncherUsage? in
            let usage = ranking.usage(for: key)
            return usage.frecency > 1 ? usage : nil
        }
        self.keys = keys
        self.usages = usages
        let used = items.enumerated().compactMap { position, item in
            usages[item.id].map { (item: item, position: position, frecency: $0.frecency) }
        }
        frequent =
            used
            .sorted { ($1.frecency, $0.position) < ($0.frecency, $1.position) }
            .prefix(Self.frequentLimit).map(\.item)
    }

    func key(for item: MenuSearchItem) -> String? { keys[item.id] }

    func usage(for item: MenuSearchItem) -> LauncherUsage { usages[item.id] ?? .unused }

    /// A shortcut outlives a title that names a state, unless a sibling answers to it as well.
    private static func key(for item: MenuSearchItem, appID: String) -> String {
        let shortcut = item.sharesShortcut ? nil : item.shortcut
        let name = shortcut.map { "\u{1E}" + $0.keycaps.joined() } ?? item.title
        return ([appID] + item.parentComponents + [name]).joined(separator: "\u{1F}")
    }
}
