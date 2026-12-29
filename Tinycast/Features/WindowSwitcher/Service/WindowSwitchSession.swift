import AppKit

@MainActor
@Observable
final class WindowSwitchSession {
    private(set) var snapshot: [WindowSwitchEntry] = []
    /// The rows the list reads: ranked once per query change, so one keystroke ranks once.
    private(set) var filtered: [WindowSwitchEntry] = []

    /// Changed when the selected row leaves, as an open Actions menu still describes it.
    private(set) var selectionLostToken = UUID()

    private var query = ""
    /// Live AX handles, so they are never observed and never outlive the show.
    @ObservationIgnored private var elements: [Int: WindowSwitchSweep.Element] = [:]
    @ObservationIgnored private var followUps: [Int: Task<Void, Never>] = [:]
    /// Where the rows that just left stood, so the selection can stay on its window.
    @ObservationIgnored var onRowsRemoved: (([Int]) -> Void)?
    /// Held only while rows are shown, so an app that quits takes its rows with it.
    @ObservationIgnored private var terminationToken: NotificationCenter.ObservationToken?

    func present(_ snapshot: WindowSwitchSweep.Snapshot) {
        cancelFollowUps()
        self.snapshot = WindowSwitchOrder.sorted(snapshot.entries)
        elements = snapshot.elements
        observeTerminations()
        applyQuery()
    }

    func element(for handle: Int) -> WindowSwitchSweep.Element? { elements[handle] }

    func reset() {
        if let terminationToken {
            NSWorkspace.shared.notificationCenter.removeObserver(terminationToken)
        }
        terminationToken = nil
        cancelFollowUps()
        snapshot = []
        filtered = []
        elements = [:]
        query = ""
    }

    func filter(_ query: String) {
        self.query = query
        applyQuery()
    }

    func remove(_ handles: Set<Int>) {
        let before = filtered
        for handle in handles {
            elements[handle] = nil
            followUps.removeValue(forKey: handle)?.cancel()
        }
        snapshot.removeAll { handles.contains($0.handle) }
        applyQuery()
        onRowsRemoved?(before.indices.filter { handles.contains(before[$0].handle) })
    }

    func selectionLost() { selectionLostToken = UUID() }

    /// Waits on what one window does next, until its row leaves or the list is dropped.
    func follow(_ handle: Int, _ operation: @escaping @MainActor () async -> Void) {
        guard followUps[handle] == nil else { return }
        followUps[handle] = Task { [weak self] in
            await operation()
            // Once cancelled, the handle may already name a window of the next sweep.
            guard !Task.isCancelled else { return }
            self?.followUps[handle] = nil
        }
    }

    func isFollowing(_ handle: Int) -> Bool { followUps[handle] != nil }

    private func cancelFollowUps() {
        for task in followUps.values { task.cancel() }
        followUps = [:]
    }

    func markMinimized(_ handle: Int) {
        guard let index = snapshot.firstIndex(where: { $0.handle == handle }) else { return }
        var entries = snapshot
        entries[index].isMinimized = true
        snapshot = WindowSwitchOrder.sorted(entries)
        applyQuery()
    }

    private func observeTerminations() {
        guard terminationToken == nil else { return }
        terminationToken = NSWorkspace.shared.notificationCenter.addObserver(
            of: NSWorkspace.shared, for: NSWorkspace.DidTerminateApplicationMessage.self
        ) { [weak self] in self?.removeWindows(of: $0.application.processIdentifier) }
    }

    private func removeWindows(of pid: pid_t) {
        let gone = Set(elements.compactMap { $0.value.app.processIdentifier == pid ? $0.key : nil })
        guard !gone.isEmpty else { return }
        remove(gone)
    }

    private func applyQuery() {
        filtered = WindowSwitchQuery.rank(
            snapshot, for: query.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
