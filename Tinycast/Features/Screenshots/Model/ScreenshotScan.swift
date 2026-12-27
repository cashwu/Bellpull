import FileIndexing
import Foundation

/// One read of the chosen folders.
nonisolated struct ScreenshotScan: Sendable {
    enum Kind: Sendable { case file, folder, other }

    /// Sorted, each path once.
    var entries: [ScreenshotEntry] = []
    /// Everything in each folder that was read in full, by folder path.
    var listings: [String: [String: Kind]] = [:]
    /// Folders left out on purpose, though a chosen folder may still be below one.
    var skipped: Set<String> = []
    /// Where each chosen folder led, by its own path. Missing when it led nowhere.
    var resolved: [String: String] = [:]
    /// Where each chosen folder is, or is expected back.
    var roots: Set<String> = []

    /// Whether a folder that was read shows the way to the image is gone. A folder that could not be
    /// read proves nothing, and neither does one below it.
    func provesGone(_ path: String, under root: String) -> Bool {
        var folder = root
        let components = path.dropFirst(root == "/" ? 0 : root.count).split(separator: "/")
        for (index, component) in components.enumerated() {
            guard let listing = listings[folder] else { return false }
            let name = String(component)
            guard listing[name] == (index == components.count - 1 ? .file : .folder) else {
                return true
            }
            folder = Self.path(folder, name)
        }
        return false
    }

    /// Whether a change in `folder` can matter: one inside a skipped folder cannot,
    /// unless a chosen folder is in between.
    func ignoresChanges(in folder: String) -> Bool {
        var folder = Substring(folder)
        while let slash = folder.lastIndex(of: "/"), slash != folder.startIndex {
            if roots.contains(String(folder)) { return false }
            if skipped.contains(String(folder)) { return true }
            folder = folder[..<slash]
        }
        return false
    }

    static func path(_ folder: String, _ name: String) -> String {
        folder == "/" ? "/" + name : folder + "/" + name
    }
}
