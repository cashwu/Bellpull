import Foundation
import SQLite3

/// The recognized text on disk, folded for search. All of it can be recognized again, so a damaged
/// file is replaced instead of repaired.
nonisolated final class ScreenshotTextStore {
    struct Record {
        let id: Int64
        let stamp: ScreenshotStamp
    }

    private static let schemaVersion = 1
    private static let schema = """
        CREATE TABLE IF NOT EXISTS texts(
          id INTEGER PRIMARY KEY, path TEXT NOT NULL UNIQUE, size INTEGER NOT NULL,
          modified INTEGER NOT NULL, text TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS folders(path TEXT PRIMARY KEY, resolved TEXT NOT NULL);
        PRAGMA user_version=\(schemaVersion);
        """
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let directory: URL
    private var database: OpaquePointer?

    init(directory: URL) {
        self.directory = directory
        if open() { return }
        close()
        Self.delete(directory)
        if open() { return }
        // Nowhere to write: this run still searches what it recognizes.
        close()
        _ = open(at: ":memory:")
    }

    deinit { close() }

    static func delete(_ directory: URL) {
        try? FileManager.default.removeItem(at: directory)
    }

    /// By path. Nil when the file is damaged.
    func records() -> [String: Record]? {
        var records: [String: Record] = [:]
        let isComplete = run("SELECT id, path, size, modified FROM texts") { row in
            records[Self.text(row, 1)] = Record(
                id: sqlite3_column_int64(row, 0),
                stamp: ScreenshotStamp(
                    size: sqlite3_column_int64(row, 2), modified: sqlite3_column_int64(row, 3)))
        }
        return isComplete ? records : nil
    }

    func save(_ text: String, path: String, stamp: ScreenshotStamp) -> Record? {
        let sql = "INSERT OR REPLACE INTO texts(path, size, modified, text) VALUES(?, ?, ?, ?)"
        guard run(sql, [.text(path), .integer(stamp.size), .integer(stamp.modified), .text(text)])
        else { return nil }
        return Record(id: sqlite3_last_insert_rowid(database), stamp: stamp)
    }

    @discardableResult
    func remove(_ ids: [Int64]) -> Bool {
        guard !ids.isEmpty else { return true }
        guard run("BEGIN") else { return false }
        for id in ids where !run("DELETE FROM texts WHERE id = ?", [.integer(id)]) {
            _ = run("ROLLBACK")
            return false
        }
        return run("COMMIT")
    }

    /// The rows whose text holds the word. Nil when the file is damaged.
    func matches(_ word: String) -> Set<Int64>? {
        var ids = Set<Int64>()
        let isComplete = run("SELECT id FROM texts WHERE instr(text, ?) > 0", [.text(word)]) { row in
            ids.insert(sqlite3_column_int64(row, 0))
        }
        return isComplete ? ids : nil
    }

    /// Where each chosen folder last led, for while it cannot be resolved.
    var resolvedFolders: [String: String] {
        get {
            var folders: [String: String] = [:]
            _ = run("SELECT path, resolved FROM folders") { folders[Self.text($0, 0)] = Self.text($0, 1) }
            return folders
        }
        set {
            _ = run("BEGIN")
            _ = run("DELETE FROM folders")
            for (path, resolved) in newValue {
                _ = run("INSERT INTO folders(path, resolved) VALUES(?, ?)", [.text(path), .text(resolved)])
            }
            _ = run("COMMIT")
        }
    }

    private enum Value {
        case integer(Int64)
        case text(String)
    }

    private func open() -> Bool {
        var directory = directory
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return false
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        return open(at: directory.appending(path: "screenshots.sqlite3").path)
    }

    /// `secure_delete`, because text the user asked to forget must not linger in free pages.
    private func open(at path: String) -> Bool {
        guard
            sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
                == SQLITE_OK,
            sqlite3_exec(database, "PRAGMA secure_delete=ON; PRAGMA synchronous=NORMAL;", nil, nil, nil)
                == SQLITE_OK,
            firstValue(of: "PRAGMA quick_check") == "ok",
            let version = firstValue(of: "PRAGMA user_version"),
            version == "0" || version == String(Self.schemaVersion)
        else { return false }
        return sqlite3_exec(database, Self.schema, nil, nil, nil) == SQLITE_OK
    }

    private func close() {
        sqlite3_close(database)
        database = nil
    }

    private func firstValue(of sql: String) -> String? {
        var value: String?
        return run(sql, row: { if value == nil { value = Self.text($0, 0) } }) ? value : nil
    }

    private func run(_ sql: String, _ values: [Value] = [], row: (OpaquePointer) -> Void = { _ in }) -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            return false
        }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() {
            let position = Int32(index + 1)
            switch value {
            case .integer(let integer): sqlite3_bind_int64(statement, position, integer)
            case .text(let text): sqlite3_bind_text(statement, position, text, -1, Self.transient)
            }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: row(statement)
            case SQLITE_DONE: return true
            default: return false
            }
        }
    }

    private static func text(_ row: OpaquePointer, _ column: Int32) -> String {
        sqlite3_column_text(row, column).map { String(cString: $0) } ?? ""
    }
}
