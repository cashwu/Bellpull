import Darwin
import Foundation
import UniformTypeIdentifiers

/// Reads the chosen folders. Nothing here opens an image or downloads a cloud-only file.
nonisolated struct ScreenshotScanner: Sendable {
    let isCloudOnly: ScreenshotLibrary.IsCloudOnly

    /// Throws only when cancelled: a folder that cannot be read is left out of `listings`.
    @concurrent func scan(_ folders: [String]) async throws -> ScreenshotScan {
        try Self.withoutMaterializing {
            var scan = ScreenshotScan()
            var isImage: [String: Bool] = [:]
            for folder in folders {
                guard let root = Self.resolve(folder) else {
                    scan.roots.insert(folder)
                    continue
                }
                scan.roots.insert(root)
                scan.resolved[folder] = root
                guard let status = Self.status(of: root), !isCloudOnly(root, status.st_flags) else {
                    continue
                }
                var pending = [root]
                while let folder = pending.popLast() {
                    try Task.checkCancellation()
                    // Also met inside another chosen folder.
                    guard scan.listings[folder] == nil else { continue }
                    pending += read(folder, into: &scan, isImage: &isImage)
                }
            }
            scan.entries.sort(by: ScreenshotEntry.precedes)
            return scan
        }
    }

    /// The image as it is now, or nil when it is gone or only in the cloud.
    func entry(at path: String) -> ScreenshotEntry? {
        Self.withoutMaterializing {
            guard let status = Self.status(of: path), status.st_mode & S_IFMT == S_IFREG,
                !isCloudOnly(path, status.st_flags)
            else { return nil }
            return Self.entry(at: path, status)
        }
    }

    /// Real paths, since that is how FSEvents reports them and how an overlap shows.
    static func resolve(_ folder: String) -> String? {
        withoutMaterializing {
            guard let resolved = realpath(folder, nil) else { return nil }
            defer { free(resolved) }
            return String(validatingCString: resolved)
        }
    }

    /// Nil when the folder can be read. Settings asks for itself, being another process.
    static func problem(with folder: URL) -> ScreenshotFolderProblem? {
        withoutMaterializing {
            var info = stat()
            guard stat(folder.path, &info) == 0 else {
                return [EACCES, EPERM].contains(errno) ? .unreadable : .missing
            }
            guard info.st_mode & S_IFMT == S_IFDIR else { return .missing }
            // Opened too, since a folder macOS protects passes `access`.
            guard access(folder.path, R_OK | X_OK) == 0, let stream = opendir(folder.path) else {
                return .unreadable
            }
            closedir(stream)
            return nil
        }
    }

    /// Returns the subfolders to read next.
    private func read(
        _ folder: String, into scan: inout ScreenshotScan, isImage: inout [String: Bool]
    ) -> [String] {
        guard let stream = opendir(folder) else { return [] }
        defer { closedir(stream) }
        var listing: [String: ScreenshotScan.Kind] = [:]
        var entries: [ScreenshotEntry] = []
        var subfolders: [String] = []
        var skipped: [String] = []
        var isDenied = false
        while true {
            errno = 0
            guard let record = readdir(stream) else {
                // A listing cut short would pass off the rest as deleted.
                if errno != 0 { return [] }
                break
            }
            let decoded = withUnsafePointer(to: &record.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(record.pointee.d_namlen) + 1) {
                    String(validatingCString: $0)
                }
            }
            // A volume that tells apart two spellings Swift calls equal gives only the first.
            guard let name = decoded, name != ".", name != "..", listing[name] == nil else { continue }
            let path = ScreenshotScan.path(folder, name)
            guard let status = Self.status(of: path) else {
                if errno == ENOENT { continue }
                isDenied = isDenied || errno == EACCES
                listing[name] = Self.kind(ofRecord: record.pointee.d_type)
                continue
            }
            let kind = Self.kind(ofMode: status.st_mode)
            listing[name] = kind
            let isHidden = name.hasPrefix(".") || status.st_flags & UInt32(UF_HIDDEN) != 0
            switch kind {
            case .file:
                guard !isHidden, Self.isImage(name, known: &isImage),
                    !isCloudOnly(path, status.st_flags)
                else { continue }
                entries.append(Self.entry(at: path, status))
            case .folder:
                if isHidden || Self.isPackage(path) {
                    skipped.append(path)
                } else if !isCloudOnly(path, status.st_flags) {
                    subfolders.append(path)
                }
            case .other: continue
            }
        }
        // Names without the right to look at them: the folder counts as unreadable.
        if isDenied { return [] }
        scan.listings[folder] = listing
        scan.entries += entries
        scan.skipped.formUnion(skipped)
        return subfolders
    }

    private static func status(of path: String) -> stat? {
        var status = stat()
        return lstat(path, &status) == 0 ? status : nil
    }

    private static func entry(at path: String, _ status: stat) -> ScreenshotEntry {
        let modified = status.st_mtimespec
        // A volume that keeps no creation time reports the epoch or before it.
        let created = status.st_birthtimespec.tv_sec > 0 ? status.st_birthtimespec : modified
        // Wrapping: the stamp is only compared, and an ancient file's nanoseconds overflow.
        return ScreenshotEntry(
            path: path, createdAt: date(created), modifiedAt: date(modified),
            stamp: ScreenshotStamp(
                size: status.st_size,
                modified: Int64(modified.tv_sec) &* 1_000_000_000 &+ Int64(modified.tv_nsec)))
    }

    private static func date(_ time: timespec) -> Date {
        Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000)
    }

    private static func kind(ofMode mode: mode_t) -> ScreenshotScan.Kind {
        switch mode & S_IFMT {
        case S_IFREG: .file
        case S_IFDIR: .folder
        default: .other
        }
    }

    private static func kind(ofRecord type: UInt8) -> ScreenshotScan.Kind {
        switch Int32(type) {
        case DT_REG: .file
        case DT_DIR: .folder
        default: .other
        }
    }

    /// A type lookup is slow next to the read itself, and a folder holds few extensions.
    private static func isImage(_ name: String, known: inout [String: Bool]) -> Bool {
        let fileExtension = (name as NSString).pathExtension.lowercased()
        if let answer = known[fileExtension] { return answer }
        let answer = UTType(filenameExtension: fileExtension)?.conforms(to: .image) ?? false
        known[fileExtension] = answer
        return answer
    }

    private static func isPackage(_ path: String) -> Bool {
        let url = URL(filePath: path, directoryHint: .isDirectory)
        return (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage ?? false
    }

    /// Per thread, and restored after, as `FileIndexCrawler` does.
    private static func withoutMaterializing<T>(_ body: () throws -> T) rethrows -> T {
        let type = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
        let previous = getiopolicy_np(type, IOPOL_SCOPE_THREAD)
        setiopolicy_np(type, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
        defer { if previous >= 0 { setiopolicy_np(type, IOPOL_SCOPE_THREAD, previous) } }
        return try body()
    }
}
