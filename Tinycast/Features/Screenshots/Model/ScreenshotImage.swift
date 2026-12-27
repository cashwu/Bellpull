import Foundation

/// One image under a chosen folder.
nonisolated struct ScreenshotImage: Identifiable, Equatable, Sendable {
    let url: URL
    let createdAt: Date
    /// A rewritten image redraws.
    let modifiedAt: Date

    var id: URL { url }
}
