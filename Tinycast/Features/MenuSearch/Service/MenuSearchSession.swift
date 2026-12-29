import Foundation

@MainActor
@Observable
final class MenuSearchSession {
    typealias WalkOperation = @Sendable (pid_t, _ showsAppleMenu: Bool) async -> [MenuSearchItem]

    enum State {
        case idle
        case reading
        case ready
    }

    private(set) var state: State = .idle
    private(set) var target: MenuSearchTarget = .noApplication
    private(set) var snapshot: [MenuSearchItem] = []
    /// The rows the list reads: filtered once per query change, so one keystroke ranks once.
    private(set) var filtered: [MenuSearchItem] = []
    /// How many of `filtered` lead as the most used items; 0 while searching.
    private(set) var frequentCount = 0
    /// Whether a query narrows the rows, so the list groups by menu only while browsing.
    private(set) var isSearching = false

    private var query = ""
    private var revision = 0
    private var appID: String?
    @ObservationIgnored private var usage = MenuItemUsage.none
    @ObservationIgnored private let ranking: LauncherRankingStore?
    @ObservationIgnored private var walkTask: Task<Void, Never>?
    @ObservationIgnored private let walkOperation: WalkOperation

    init(ranking: LauncherRankingStore? = nil) {
        self.ranking = ranking
        walkOperation = { pid, showsAppleMenu in
            await Task.detached(priority: .userInitiated) {
                let deadline = ContinuousClock.now + AXMenuAccess.walkBudget
                let application = AXMenuAccess.application(for: pid)
                let bar = AXMenuAccess.readTopLevel(in: application, deadline: deadline)
                let roots = showsAppleMenu ? bar : MenuSnapshotPolicy.excludingAppleMenu(bar)
                return MenuSnapshotPolicy.collect(roots) { ContinuousClock.now >= deadline }
            }.value
        }
    }

    init(ranking: LauncherRankingStore? = nil, walkOperation: @escaping WalkOperation) {
        self.ranking = ranking
        self.walkOperation = walkOperation
    }

    var targetName: String? {
        switch target {
        case .searchable(let name), .excluded(let name), .menuLess(let name): name
        case .selfTarget, .noApplication: nil
        }
    }

    func present(target: MenuSearchTarget, snapshot: [MenuSearchItem]) {
        revision &+= 1
        walkTask?.cancel()
        walkTask = nil
        self.target = target
        self.snapshot = snapshot
        appID = nil
        state = .ready
        readUsage()
        applyQuery()
    }

    func startWalk(
        target: MenuSearchTarget, pid: pid_t, showsAppleMenu: Bool, appID: String? = nil,
        canRead: @escaping @MainActor () -> Bool = { true },
        onReady: @escaping @MainActor () -> Void = {}
    ) {
        revision &+= 1
        walkTask?.cancel()
        self.target = target
        self.appID = appID
        usage = .none
        snapshot = []
        filtered = []
        frequentCount = 0
        state = .reading
        let revision = self.revision
        walkTask = Task { [weak self] in
            let items = await self?.walkOperation(pid, showsAppleMenu) ?? []
            guard let self, self.revision == revision else { return }
            self.snapshot = canRead() ? items : []
            self.state = .ready
            self.readUsage()
            self.applyQuery()
            self.walkTask = nil
            onReady()
        }
    }

    func reset() {
        revision &+= 1
        walkTask?.cancel()
        walkTask = nil
        target = .noApplication
        snapshot = []
        filtered = []
        frequentCount = 0
        appID = nil
        usage = .none
        query = ""
        isSearching = false
        state = .idle
    }

    func filter(_ query: String) {
        self.query = query
        applyQuery()
    }

    /// What to record once `item` has really been pressed.
    func visit(of item: MenuSearchItem) -> MenuItemUsage.Visit? {
        usage.key(for: item).map { MenuItemUsage.Visit(key: $0, query: isSearching ? query : nil) }
    }

    func hasRanking(_ item: MenuSearchItem) -> Bool { usage.usage(for: item) != .unused }

    func resetRanking(of item: MenuSearchItem) {
        guard let ranking, let key = usage.key(for: item) else { return }
        ranking.reset(itemKey: key)
        readUsage()
        applyQuery()
    }

    /// The row showing the item that `key` stands for, which may have been retitled since.
    func index(ofKey key: String) -> Int? { filtered.firstIndex { usage.key(for: $0) == key } }

    /// Read once per snapshot: nothing is recorded while a list is open, and a reset re-reads it.
    private func readUsage() {
        guard let ranking else { return }
        usage = MenuItemUsage(appID: appID, items: snapshot, ranking: ranking.snapshot())
    }

    private func applyQuery() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        isSearching = !trimmed.isEmpty
        guard isSearching else {
            let frequent = usage.frequent
            let lifted = Set(frequent.map(\.id))
            filtered = frequent + snapshot.filter { !lifted.contains($0.id) }
            frequentCount = frequent.count
            return
        }
        frequentCount = 0
        filtered = MenuSearchQuery.rank(snapshot, for: trimmed, usage: usage)
    }
}
