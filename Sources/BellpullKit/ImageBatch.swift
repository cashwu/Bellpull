import Darwin
import Foundation

public enum ImageBatch {
    // Keep an immutable snapshot, independent of subsequent edits to a selected file.
    // Unlink after mapping so cancellation and process exit require no cleanup pass.
    private static func snapshot(_ bytes: Data) throws -> Data {
        guard bytes.count >= 256 * 1024 else { return bytes }
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try write(bytes, to: file, mode: 0o600)
        defer { try? FileManager.default.removeItem(at: file) }
        return try Data(contentsOf: file, options: .alwaysMapped)
    }

    private static func write(_ bytes: Data, to file: URL, mode: mode_t?) throws {
        let fd = open(file.path, O_WRONLY | O_CREAT | O_EXCL, mode == nil ? 0o666 : 0o600)
        guard fd >= 0 else {
            if errno == EEXIST { throw CocoaError(.fileWriteFileExists) }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: bytes)
            if let mode, fchmod(fd, mode) != 0 {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            try handle.close()
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }

    public struct Input: Sendable {
        public let file: URL?
        public let data: Data

        public init(file: URL) throws {
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
            self.file = file
            data = try snapshot(Data(contentsOf: file))
        }

        public init(data: Data) {
            self.data = data
            file = nil
        }
    }

    public struct Output: Sendable {
        public let data: Data
        public let format: String
        public func staged() throws -> Self {
            try Self(data: snapshot(data), format: format)
        }

        public init(data: Data, format: String) {
            self.data = data
            self.format = format
        }
    }

    private static func unchanged(_ file: URL, _ bytes: Data) throws -> Bool {
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { return false }
        return try Data(contentsOf: file) == bytes
    }

    public static func save(_ inputs: [Input], _ outputs: [Output], folder: URL?,
                            replace: Bool, check: () throws -> Void) throws -> [URL] {
        guard inputs.count == outputs.count, !inputs.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        var written = [(url: URL, original: URL?, data: Data)]()
        var swapped = Set<URL>()
        do {
            for (input, output) in zip(inputs, outputs) {
                try check()
                guard !output.data.isEmpty, !output.format.isEmpty,
                      output.format.utf8.allSatisfy({ (48...57).contains($0) || (97...122).contains($0) }),
                      let directory = folder ?? input.file?.deletingLastPathComponent() else {
                    throw CocoaError(.fileWriteInvalidFileName)
                }
                let original = replace && folder == nil && input.file?.pathExtension.lowercased() == output.format
                    ? input.file : nil
                let base = (input.file?.deletingPathExtension().lastPathComponent ?? "Image") + (original == nil ? "" : "-backup")
                var number = 1
                while true {
                    let name = number == 1 ? base : "\(base)-\(number)"
                    let url = directory.appending(path: name).appendingPathExtension(output.format)
                    do {
                        var mode: mode_t?
                        if let source = input.file {
                            let attributes = try FileManager.default.attributesOfItem(atPath: source.path)
                            if let permissions = attributes[.posixPermissions] as? NSNumber {
                                mode = permissions.uint16Value & 0o666
                            }
                        }
                        try write(output.data, to: url, mode: mode)
                        written.append((url, original, output.data))
                        break
                    } catch CocoaError.fileWriteFileExists {
                        number += 1
                        try check()
                    }
                }
            }
            for (input, entry) in zip(inputs, written) {
                guard let original = entry.original else { continue }
                guard try unchanged(original, input.data),
                      try unchanged(entry.url, entry.data) else { throw CocoaError(.fileWriteFileExists) }
                try check()
                // A single filesystem operation leaves the old file at the backup path.
                guard renamex_np(entry.url.path, original.path, UInt32(RENAME_SWAP)) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                swapped.insert(entry.url)
            }
            try check()
            return written.map { $0.original ?? $0.url }
        } catch {
            for entry in written.reversed() {
                if let original = entry.original, swapped.contains(entry.url) {
                    guard (try? unchanged(original, entry.data)) == true,
                          renamex_np(entry.url.path, original.path, UInt32(RENAME_SWAP)) == 0 else { continue }
                    swapped.remove(entry.url)
                }
                if (try? unchanged(entry.url, entry.data)) == true {
                    try? FileManager.default.removeItem(at: entry.url)
                }
            }
            throw error
        }
    }
}
