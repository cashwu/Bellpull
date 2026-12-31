/// Why the screen has no images to show.
nonisolated enum ScreenshotEmptyState: Equatable, Sendable {
    /// The folders have not been read yet, so nothing can be said.
    case loading
    case noFolders, unreadable, noImages
    /// Some images may still turn out to match.
    case noMatches(pendingCount: Int)

    init(results: ScreenshotResults?, folderCount: Int) {
        if folderCount == 0 {
            self = .noFolders
        } else if let results {
            if results.unreadableFolders.count >= folderCount {
                self = .unreadable
            } else if results.query.isEmpty {
                self = .noImages
            } else {
                self = .noMatches(pendingCount: results.pendingCount)
            }
        } else {
            self = .loading
        }
    }
}
