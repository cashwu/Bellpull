import FileIndexing
import Foundation

/// The images and their text, off the main actor. `ScreenshotLibrary` decides when anything runs.
///
/// Reads and recognitions check cancellation here, on the actor: the library cancels them before it
/// queues `configure`, so none begun under old folders can land after it.
actor ScreenshotIndex {
    enum Outcome: Sendable {
        case settled
        /// To be tried again once `allowRetry` is given the same id.
        case retry(UUID)
    }

    private struct Failure {
        let stamp: ScreenshotStamp
        var count = 0
        /// The retry it is waiting for.
        var retry: UUID?
    }

    private static let maximumAttempts = 3

    private let directory: URL
    private let scanner: ScreenshotScanner
    private var store: ScreenshotTextStore?
    private var folders: [URL] = []
    /// Nil until the current folders have been read.
    private var entries: [ScreenshotEntry]?
    private var unreadableFolders: [URL] = []
    private var records: [String: ScreenshotTextStore.Record] = [:]
    private var failures: [String: Failure] = [:]

    init(directory: URL, scanner: ScreenshotScanner) {
        self.directory = directory
        self.scanner = scanner
    }

    /// Nil turns the index off and deletes the text; a folder no longer listed loses its own.
    func configure(_ folders: [URL]?) {
        self.folders = folders ?? []
        entries = nil
        unreadableFolders = []
        guard folders != nil else {
            store = nil
            records = [:]
            failures = [:]
            ScreenshotTextStore.delete(directory)
            return
        }
        if store == nil { openStore() }
        forgetOutside(
            resolved: self.folders.reduce(into: [:]) { $0[$1.path] = ScreenshotScanner.resolve($1.path) })
    }

    func apply(_ scan: ScreenshotScan) {
        guard !Task.isCancelled else { return }
        let roots = forgetOutside(resolved: scan.resolved)
        let stamps = Dictionary(uniqueKeysWithValues: scan.entries.map { ($0.path, $0.stamp) })
        // A nested chosen folder that is missing keeps its text, even where its parent could be read.
        func isGone(_ path: String) -> Bool {
            roots.allSatisfy { !FileSearchScope.contains($0, path) || scan.provesGone(path, under: $0) }
        }
        forget { path, record in
            stamps[path].map { $0 != record.stamp } ?? isGone(path)
        }
        failures = failures.filter { stamps[$0.key] != nil || !isGone($0.key) }
        entries = scan.entries
        unreadableFolders = folders.filter { folder in
            scan.resolved[folder.path].flatMap { scan.listings[$0] } == nil
        }
    }

    func results(for query: ScreenshotQuery) -> ScreenshotResults? {
        guard !Task.isCancelled, let entries else { return nil }
        var matching = entries
        for word in query.words where !matching.isEmpty {
            let ids = matches(word)
            matching.removeAll { entry in
                if let record = record(for: entry), ids.contains(record.id) { return false }
                return entry.foldedName.range(of: word, options: .literal) == nil
            }
        }
        return ScreenshotResults(
            query: query.text, images: matching.map(\.image),
            pendingCount: entries.count { isPending($0) }, unreadableFolders: unreadableFolders)
    }

    /// The newest image that still needs reading and is not waiting to be retried.
    func next() -> ScreenshotEntry? {
        guard !Task.isCancelled else { return nil }
        while let entry = entries?.first(where: { isPending($0) && failure(for: $0)?.retry == nil }) {
            if isUnchanged(entry) { return entry }
        }
        return nil
    }

    /// Nil text is a failed recognition.
    func finish(_ entry: ScreenshotEntry, text: String?) -> Outcome {
        guard !Task.isCancelled,
            entries?.contains(where: { $0.path == entry.path && $0.stamp == entry.stamp })
                == true, isUnchanged(entry)
        else { return .settled }
        if let text,
            let record = store?.save(
                SearchNormalization.fold(text), path: entry.path, stamp: entry.stamp)
        {
            records[entry.path] = record
            failures[entry.path] = nil
            return .settled
        }
        var failure = failure(for: entry) ?? Failure(stamp: entry.stamp)
        failure.count += 1
        failure.retry = failure.count < Self.maximumAttempts ? UUID() : nil
        failures[entry.path] = failure
        return failure.retry.map { .retry($0) } ?? .settled
    }

    /// A no-op for a retry whose failure has since been forgotten or followed by another.
    func allowRetry(_ id: UUID, at path: String) {
        guard failures[path]?.retry == id else { return }
        failures[path]?.retry = nil
    }

    /// Looks at the file again. One that changed takes its new place in the list, or leaves it.
    private func isUnchanged(_ entry: ScreenshotEntry) -> Bool {
        let current = scanner.entry(at: entry.path)
        if let current, current.stamp == entry.stamp { return true }
        entries?.removeAll { $0.path == entry.path }
        if let current {
            forget { path, _ in path == entry.path }
            entries?.append(current)
            entries?.sort(by: ScreenshotEntry.precedes)
        }
        return false
    }

    private func record(for entry: ScreenshotEntry) -> ScreenshotTextStore.Record? {
        records[entry.path].flatMap { $0.stamp == entry.stamp ? $0 : nil }
    }

    private func failure(for entry: ScreenshotEntry) -> Failure? {
        failures[entry.path].flatMap { $0.stamp == entry.stamp ? $0 : nil }
    }

    private func isPending(_ entry: ScreenshotEntry) -> Bool {
        record(for: entry) == nil && (failure(for: entry)?.count ?? 0) < Self.maximumAttempts
    }

    /// Drops the text under none of the chosen folders, and returns where those lead.
    @discardableResult
    private func forgetOutside(resolved: [String: String]) -> [String] {
        let known = store?.resolvedFolders ?? [:]
        let current = folders.reduce(into: [String: String]()) {
            $0[$1.path] = resolved[$1.path] ?? known[$1.path]
        }
        if current != known { store?.resolvedFolders = current }
        let roots = Array(current.values)
        forget { path, _ in !roots.contains { FileSearchScope.contains($0, path) } }
        return roots
    }

    private func forget(where isForgotten: (String, ScreenshotTextStore.Record) -> Bool) {
        let forgotten = records.filter { isForgotten($0.key, $0.value) }
        guard !forgotten.isEmpty else { return }
        for path in forgotten.keys { records[path] = nil }
        if store?.remove(forgotten.values.map(\.id)) != true { rebuildStore() }
    }

    private func matches(_ word: String) -> Set<Int64> {
        if let ids = store?.matches(word) { return ids }
        rebuildStore()
        return []
    }

    private func openStore() {
        let store = ScreenshotTextStore(directory: directory)
        self.store = store
        records = store.records() ?? [:]
    }

    /// Text that cannot be deleted or read is worth less than starting over.
    private func rebuildStore() {
        store = nil
        ScreenshotTextStore.delete(directory)
        openStore()
    }
}
