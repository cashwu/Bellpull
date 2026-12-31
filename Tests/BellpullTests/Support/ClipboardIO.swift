import Foundation

@testable import Bellpull

func derivativeQueueDrained() async {
    await withCheckedContinuation { continuation in
        ImageDerivative.queue.async { continuation.resume() }
    }
}

extension ClipboardStore {
    /// Fills a history the way a restore does, off the main actor, then refreshes the open store.
    @discardableResult
    func importEntries(_ entries: [ClipboardItem]) async -> Int? {
        let inserted = await Self.importByDate(entries, inDatabaseAt: dbURL)
        if !Task.isCancelled, isOpen, let inserted, inserted > 0 { load() }
        return inserted
    }

    /// Oldest first, so the newest ends up with the highest rowid: `load` orders by it.
    @concurrent
    private static func importByDate(_ entries: [ClipboardItem], inDatabaseAt url: URL) async -> Int? {
        importStoredItems(inDatabaseAt: url, entries.sorted { $0.createdAt < $1.createdAt })
    }
}
