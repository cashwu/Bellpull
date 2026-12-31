import Foundation

nonisolated struct ScreenshotResults: Equatable, Sendable {
    /// Trimmed; empty while browsing.
    let query: String
    /// Newest first.
    let images: [ScreenshotImage]
    /// Images whose text is still to come, whether or not they match the query.
    let pendingCount: Int
    /// Chosen folders that are missing, not allowed, or only in the cloud.
    let unreadableFolders: [URL]
}
