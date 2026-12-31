import Foundation
import Observation
import Testing

@testable import Bellpull

/// E1–E17 and E19 of the design, over a store in a scratch folder and menus made up here.
@MainActor
@Suite("Menu Item Ranking")
struct MenuItemRankingTests {
    private static let textEdit = "com.apple.TextEdit"
    private static let finder = "com.apple.finder"
    private static let undoKey = MenuSearchShortcut.commandEquivalent(character: "Z", modifiers: 0)

    private let scratch: ScratchDirectory
    private let store: LauncherRankingStore

    init() throws {
        scratch = try ScratchDirectory("menu-item-ranking")
        store = LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json"))
    }

    // MARK: - The frequent section

    @Test("E1: used items lead the list, best first, and leave their own menus")
    func usedItemsLeadWhileBrowsing() async throws {
        let menus = [item("New"), item("Open"), item("Copy", in: "Edit"), item("Paste", in: "Edit")]
        try await run("Copy", in: menus)
        try await run("Copy", in: menus)
        try await run("New", in: menus)

        let session = await open(menus)
        #expect(session.filtered.map(\.title) == ["Copy", "New", "Open", "Paste"])
        #expect(session.frequentCount == 2)
        #expect(session.snapshot == menus)
    }

    @Test("E2: only the five most used are lifted out")
    func frequentIsCapped() async throws {
        let menus = (1...7).map { item("Item \($0)") }
        for number in 1...6 {
            for _ in 0..<(number == 1 ? 1 : 2) { try await run("Item \(number)", in: menus) }
        }
        let session = await open(menus)
        #expect(session.frequentCount == 5)
        #expect(
            Set(session.filtered.prefix(5).map(\.title))
                == ["Item 2", "Item 3", "Item 4", "Item 5", "Item 6"])
        #expect(session.filtered.dropFirst(5).map(\.title) == ["Item 1", "Item 7"])
    }

    @Test("E3: with nothing recorded, browsing and searching keep their order")
    func nothingRecordedChangesNothing() async {
        let menus = [item("Paste", in: "Edit"), item("Page"), item("Pa"), item("Map")]
        let session = await open(menus)
        #expect(session.filtered == menus)
        #expect(session.frequentCount == 0)
        session.filter("pa")
        #expect(session.filtered == MenuSearchQuery.rank(menus, for: "pa"))
        #expect(session.filtered.map(\.title) == ["Pa", "Page", "Paste"])
    }

    // MARK: - Searching

    @Test("E4: what a query picked before leads its shorter forms too")
    func aLearnedQueryLeads() async throws {
        let menus = [item("Exit"), item("Export as PDF")]
        #expect(await results("e", in: menus) == ["Exit", "Export as PDF"])
        try await run("Export as PDF", in: menus, searching: "ex")
        #expect(await results("e", in: menus) == ["Export as PDF", "Exit"])
        #expect(await results("ex", in: menus) == ["Export as PDF", "Exit"])
    }

    @Test("E5: the same query beats a longer one, however often that was used")
    func theExactQueryBeatsALongerOne() async throws {
        let menus = [item("Paste"), item("Print")]
        try await run("Print", in: menus, searching: "p")
        for _ in 0..<3 { try await run("Paste", in: menus, searching: "pa") }
        #expect(await results("p", in: menus) == ["Print", "Paste"])
        #expect(await results("pa", in: menus).first == "Paste")
    }

    @Test("E6: a title typed in full wins over a learned query")
    func aFullTitleWins() async throws {
        let menus = [item("Copy"), item("Copy Style")]
        try await run("Copy Style", in: menus, searching: "copy")
        #expect(await results("copy", in: menus) == ["Copy", "Copy Style"])
        #expect(await results("cop", in: menus) == ["Copy Style", "Copy"])
    }

    @Test("E6: up to three characters, counted as typed, the learned query wins over the full title")
    func aShortFullTitleDoesNotWin() async throws {
        for (title, longer) in [("Cut", "Cut Style"), ("拷貝", "拷貝樣式")] {
            let menus = [item(title), item(longer)]
            #expect(await results(title, in: menus) == [title, longer])
            try await run(longer, in: menus, searching: title)
            #expect(await results(title, in: menus) == [longer, title])
        }
    }

    @Test("E19: of two items picked by the same text, the more used leads")
    func theMoreUsedOfTwoLearnedLeads() async throws {
        let menus = [item("Page"), item("Map")]
        try await run("Page", in: menus, searching: "a")
        try await run("Page", in: menus, searching: "p")
        for _ in 0..<3 { try await run("Map", in: menus, searching: "p") }
        #expect(await results("p", in: menus) == ["Map", "Page"])
    }

    @Test("E7: use orders items that match alike, and no further")
    func useOrdersWithinOneKindOfMatch() async throws {
        let menus = [item("Pa"), item("Page"), item("Paste"), item("Map")]
        try await run("Paste", in: menus)
        try await run("Map", in: menus)
        try await run("Map", in: menus)
        #expect(await results("pa", in: menus) == ["Pa", "Paste", "Page"])
        #expect(await results("ma", in: menus) == ["Map"])
        #expect(await results("a", in: menus).first == "Map")
    }

    @Test("E8: a record never lists an item the text does not match")
    func aRecordDoesNotMatchByItself() async throws {
        let menus = [item("Copy")]
        try await run("Copy", in: menus, searching: "copy")
        #expect(await results("zzz", in: menus).isEmpty)
    }

    // MARK: - Which item is which

    @Test("E9: a retitled item is still the same by its shortcut")
    func aShortcutOutlivesTheTitle() async throws {
        try await run("Undo Typing", in: [item("Undo Typing", in: "Edit", key: Self.undoKey)])
        let session = await open([item("Cut", in: "Edit"), item("Undo Paste", in: "Edit", key: Self.undoKey)])
        #expect(session.filtered.map(\.title) == ["Undo Paste", "Cut"])
        #expect(session.frequentCount == 1)

        let elsewhere = await open([item("Undo Paste", in: "History", key: Self.undoKey)])
        #expect(elsewhere.frequentCount == 0)
    }

    @Test("E10: without a shortcut the title is the identity")
    func aRetitledItemWithoutAShortcutIsNew() async throws {
        try await run("Show Ruler", in: [item("Show Ruler")])
        #expect(await open([item("Hide Ruler")]).frequentCount == 0)
        #expect(await open([item("Show Ruler")]).frequentCount == 1)
    }

    @Test("E11: siblings sharing a shortcut go by their titles, whichever of them is enabled")
    func aSharedShortcutIdentifiesNothing() async throws {
        let both = tabs(tab: true, window: true)
        try await run("Close Tab", in: both)
        let session = await open(both)
        #expect(session.filtered.map(\.title) == ["Close Tab", "Close Window"])
        #expect(session.frequentCount == 1)
        #expect(await open(tabs(tab: true, window: false)).frequentCount == 1)
        #expect(await open(tabs(tab: false, window: true)).frequentCount == 0)
    }

    @Test("E11: two keys drawn alike count as one shortcut")
    func keysDrawnAlikeAreShared() async throws {
        let leaves = zip(["Delete", "Erase"], ["\u{08}", "\u{7F}"]).map {
            MenuTreeNode(title: $0, shortcut: .commandEquivalent(character: $1, modifiers: 0))
        }
        let menus = MenuSnapshotPolicy.collect([MenuTreeNode(title: "Edit", children: leaves)])
        try await run("Erase", in: menus)
        #expect(await open(menus).filtered.map(\.title) == ["Erase", "Delete"])
        #expect(await open(menus).frequentCount == 1)
    }

    private func tabs(tab: Bool, window: Bool) -> [MenuSearchItem] {
        let key = MenuSearchShortcut.commandEquivalent(character: "W", modifiers: 0)
        let leaves = [
            MenuTreeNode(title: "Close Window", isEnabled: window, shortcut: key),
            MenuTreeNode(title: "Close Tab", isEnabled: tab, shortcut: key)
        ]
        return MenuSnapshotPolicy.collect([MenuTreeNode(title: "File", children: leaves)])
    }

    @Test("E12: each app has its own record, and one without an identifier has none")
    func recordsArePerApp() async throws {
        let menus = [item("Open"), item("New")]
        try await run("New", in: menus)
        #expect(await open(menus, of: Self.finder).frequentCount == 0)
        #expect(await open(menus).frequentCount == 1)
        let unnamed = await open(menus, of: nil)
        #expect(unnamed.frequentCount == 0)
        #expect(unnamed.visit(of: menus[0]) == nil)
    }

    @Test("E13: the text typed is remembered folded, and browsing remembers none")
    func whatIsRecorded() async throws {
        let menus = [item("New"), item("Copy", in: "Edit")]
        try await run("New", in: menus, searching: " New ")
        try await run("Copy", in: menus)
        let terms = store.visits.mapValues(\.searchTerms)
        #expect(terms.count == 2)
        #expect(terms.first { $0.key.hasSuffix("New") }?.value == ["new"])
        #expect(terms.first { $0.key.hasSuffix("Copy") }?.value == [])
    }

    // MARK: - Resetting

    @Test("E14: resetting one item puts it back and leaves the others")
    func resettingOneItem() async throws {
        let menus = [item("Open"), item("New"), item("Close")]
        try await run("New", in: menus)
        try await run("Close", in: menus)
        let session = await open(menus)
        let new = menus[1]
        #expect(session.hasRanking(new))
        #expect(!session.hasRanking(menus[0]))

        session.resetRanking(of: new)
        #expect(!session.hasRanking(new))
        #expect(session.filtered.map(\.title) == ["Close", "Open", "New"])
        #expect(session.frequentCount == 1)
        #expect(store.visits.count == 1)
    }

    @Test("E14: the reset row keeps the highlight on its item, and an unused item has no menu")
    func theResetRowFollowsItsItem() async throws {
        let menus = [item("Open"), item("Close"), item("New")]
        try await run("New", in: menus)
        let session = await open(menus)
        let palette = PaletteState()
        #expect(actions(for: menus[0], in: session, palette) == nil)
        let menu = try #require(actions(for: menus[2], in: session, palette))
        try #require(menu.items.count == 2)

        let token = palette.followToken
        menu.items[1].action()
        #expect(palette.selection == 2)
        #expect(palette.followToken != token)
        #expect(actions(for: menus[2], in: session, palette) == nil)
    }

    private func actions(
        for item: MenuSearchItem, in session: MenuSearchSession, _ palette: PaletteState
    ) -> PopoverMenuContent? {
        MenuItemActionsMenu.content(for: item, in: session, palette: palette, primaryTitle: "Run") {}
    }

    // MARK: - Reopening

    @Test("a walk in progress offers none of the last list's items")
    func readingListsNothing() async throws {
        let menus = [item("New")]
        try await run("New", in: menus)
        let session = await open(menus)
        session.startWalk(
            target: .searchable(name: "App"), pid: 1, showsAppleMenu: true, appID: Self.textEdit)
        session.filter("")
        #expect(session.filtered.isEmpty)
        #expect(session.frequentCount == 0)
    }

    @Test("E17: the item just run is found again after it moved or was retitled")
    func theItemRunIsFoundAgain() async throws {
        let before = [item("Open"), item("Copy", in: "Edit"), item("Undo Typing", in: "Edit", key: Self.undoKey)]
        let key = try #require(await open(before).visit(of: before[2])).key
        try await run("Undo Typing", in: before)
        let after = [item("Open"), item("Copy", in: "Edit"), item("Undo Paste", in: "Edit", key: Self.undoKey)]
        #expect(await open(after).index(ofKey: key) == 0)
        #expect(await open(Array(after.dropLast())).index(ofKey: key) == nil)
    }

    @Test("E17: a screen that comes back highlights the item just run")
    func aRestoredScreenFollowsTheItem() async throws {
        let menus = [item("Open"), item("Copy", in: "Edit"), item("Paste", in: "Edit")]
        let palette = PaletteState()
        palette.prepare(mode: .menuSearch)
        palette.selection = 2
        let session = await open(menus)
        let visit = try #require(session.visit(of: menus[2]))
        let returning = MenuSearchReturn(key: visit.key, palette: palette)
        store.visit(itemKey: visit.key, query: visit.query)

        returning.restoreSelection(in: await open(menus), palette: palette)
        #expect(palette.selection == 0)
    }

    @Test("E17: a fresh screen, another query or another app keeps its own selection")
    func anythingElseKeepsItsSelection() async throws {
        let menus = [item("Open"), item("Copy", in: "Edit")]
        let palette = PaletteState()
        palette.prepare(mode: .menuSearch)
        let session = await open(menus)
        let returning = MenuSearchReturn(
            key: try #require(session.visit(of: menus[1])).key, palette: palette)

        returning.restoreSelection(in: await open(menus, of: Self.finder), palette: palette)
        #expect(palette.selection == 0)
        palette.query = "o"
        returning.restoreSelection(in: session, palette: palette)
        #expect(palette.selection == 0)
        palette.prepare(mode: .menuSearch)
        returning.restoreSelection(in: session, palette: palette)
        #expect(palette.selection == 0)
    }

    // MARK: - Clearing and moving the whole record

    @Test("E15: resetting everything reaches the other process and not the launcher's record")
    func resettingEverything() async throws {
        let launcher = LauncherRankingStore(fileURL: scratch.url.appending(path: "launcher.json"))
        launcher.visit(itemKey: "app", query: "a")
        try await run("New", in: [item("New")])
        await store.flush()
        let peer = LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json"))
        #expect(!peer.isEmpty)

        peer.resetAll()
        await peer.flush()
        store.reload()
        #expect(store.isEmpty)
        #expect(await open([item("New")]).frequentCount == 0)
        #expect(!launcher.isEmpty)
    }

    private struct Stores: LearningStores {
        let launcherRanking: LauncherRankingStore
        let frequentEmoji: FrequentEmojiStore
        let calcHistory: CalculatorHistoryStore
        let menuItemRanking: LauncherRankingStore
    }

    @Test("E16: a backup replaces the record, and an older one leaves it alone")
    func restoringABackup() async throws {
        let menus = [item("New"), item("Copy", in: "Edit")]
        let stores = Stores(
            launcherRanking: LauncherRankingStore(fileURL: scratch.url.appending(path: "launcher.json")),
            frequentEmoji: FrequentEmojiStore(fileURL: scratch.url.appending(path: "emoji.json")),
            calcHistory: CalculatorHistoryStore(fileURL: scratch.url.appending(path: "calculator.json")),
            menuItemRanking: store)
        try await run("New", in: menus, searching: "ne")
        let saved = store.visits
        var plan = BackupComposer.Plan(categories: [.learning], appVersion: "1")
        try BackupComposer.gatherLearning(from: stores, into: &plan)
        #expect(plan.learningRecords == 1)
        let bundle = BackupBundle(root: scratch.url.appending(path: "bundle"))
        _ = try BackupComposer.write(plan, into: bundle)
        plan.learning[.menuItems] = nil
        let old = BackupBundle(root: scratch.url.appending(path: "old"))
        _ = try BackupComposer.write(plan, into: old)
        store.resetAll()
        try await run("Copy", in: menus)

        #expect(BackupApplier.applyLearning(old, to: stores) == 0)
        #expect(await open(menus).filtered.first?.title == "Copy")
        #expect(BackupApplier.applyLearning(bundle, to: stores) == 1)
        #expect(store.visits.mapValues(\.searchTerms) == saved.mapValues(\.searchTerms))
        #expect(await open(menus).filtered.map(\.title) == ["New", "Copy"])
    }

    // MARK: - Helpers

    private func item(
        _ title: String, in menu: String = "File", key: MenuSearchShortcut? = nil
    ) -> MenuSearchItem {
        MenuSearchItem(title: title, parentComponents: [menu], shortcut: key)
    }

    private func open(
        _ items: [MenuSearchItem], of appID: String? = MenuItemRankingTests.textEdit
    ) async -> MenuSearchSession {
        let session = MenuSearchSession(ranking: store) { _, _ in items }
        await withCheckedContinuation { continuation in
            session.startWalk(
                target: .searchable(name: "App"), pid: 1, showsAppleMenu: true, appID: appID,
                onReady: { continuation.resume() })
        }
        return session
    }

    private func results(_ query: String, in items: [MenuSearchItem]) async -> [String] {
        let session = await open(items)
        session.filter(query)
        return session.filtered.map(\.title)
    }

    /// Runs one item the way activation does: the visit is taken first and recorded after.
    private func run(_ title: String, in items: [MenuSearchItem], searching query: String = "") async throws {
        let session = await open(items)
        session.filter(query)
        let item = try #require(session.filtered.first { $0.title == title })
        let visit = session.visit(of: item)
        session.reset()
        if let visit { store.visit(itemKey: visit.key, query: visit.query) }
    }
}
