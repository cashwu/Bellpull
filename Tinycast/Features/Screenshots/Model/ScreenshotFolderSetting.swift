import FileIndexing
import Foundation

/// A chosen folder as settings keep it: absolute, or `~`-relative so it means the same on every Mac.
nonisolated enum ScreenshotFolderSetting {
    /// Each folder once. One that names no folder is dropped.
    static func normalize(_ folders: [String], homeDirectory: URL) -> [String] {
        FileSearchScope.normalize(
            folders.filter { url(for: $0, homeDirectory: homeDirectory) != nil },
            homeDirectory: homeDirectory)
    }

    /// Nil for a path neither absolute nor under `~`, which `expand` would turn into some other folder.
    static func url(for folder: String, homeDirectory: URL) -> URL? {
        guard folder == "~" || folder.hasPrefix("~/") || folder.hasPrefix("/") else { return nil }
        return FileSearchScope.expand(folder, homeDirectory: homeDirectory)
    }
}
