import Foundation

/// Tells one version of a file from the next, exactly where a `Date` would round.
nonisolated struct ScreenshotStamp: Equatable, Sendable {
    let size: Int64
    let modified: Int64
}

/// An image as the last read of its folder found it.
nonisolated struct ScreenshotEntry: Equatable, Sendable {
    let path: String
    let image: ScreenshotImage
    let stamp: ScreenshotStamp
    let foldedName: String

    init(path: String, createdAt: Date, modifiedAt: Date, stamp: ScreenshotStamp) {
        self.path = path
        self.stamp = stamp
        image = ScreenshotImage(
            url: URL(filePath: path, directoryHint: .notDirectory), createdAt: createdAt,
            modifiedAt: modifiedAt)
        foldedName = SearchNormalization.fold(String(path[path.lastIndex(of: "/")!...].dropFirst()))
    }

    /// Newest first; the path settles a tie, so the order never shifts between reads.
    static func precedes(_ a: ScreenshotEntry, _ b: ScreenshotEntry) -> Bool {
        a.image.createdAt == b.image.createdAt
            ? a.path < b.path : a.image.createdAt > b.image.createdAt
    }
}
