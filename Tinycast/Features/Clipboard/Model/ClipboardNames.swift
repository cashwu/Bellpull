import Foundation
import SQLite3

// Spelled as the C macro in sqlite3.h, which isn't imported into Swift.
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Names given to history entries, in a table of their own so the official build can share the file.
enum ClipboardNames {
    /// Created by the first write, never by opening: a failure there would discard the history.
    private static let schema = """
        CREATE TABLE IF NOT EXISTS item_names(item_id TEXT NOT NULL UNIQUE, name TEXT NOT NULL);
        CREATE TRIGGER IF NOT EXISTS item_names_ad AFTER DELETE ON items BEGIN
          DELETE FROM item_names WHERE item_id = old.id;
        END;
        """

    /// One line without stray spaces; nil when nothing is left, which removes the name.
    static func normalized(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? nil : words.joined(separator: " ")
    }

    /// Empty when no entry was ever named; nil when the names could not be read.
    static func read(from db: OpaquePointer?) -> [UUID: String]? {
        guard let exists = rows("SELECT name, '' FROM sqlite_master WHERE name = 'item_names'", in: db)
        else { return nil }
        guard !exists.isEmpty else { return [:] }
        guard let stored = rows("SELECT item_id, name FROM item_names", in: db) else { return nil }
        let names = stored.compactMap { id, name in UUID(uuidString: id).map { ($0, name) } }
        return Dictionary(names, uniquingKeysWith: { _, new in new })
    }

    static func read(inDatabaseAt url: URL) -> [UUID: String]? {
        withDatabase(at: url) { read(from: $0) }
    }

    /// False when the entry is gone or the write failed, with nothing changed. Nil removes the name
    /// an entry has.
    static func save(_ name: String?, for id: UUID, in db: OpaquePointer?) -> Bool {
        transaction(in: db) {
            if let name { return write(name, for: id, in: db) == 1 }
            // Deleting an entry takes its name along, so a gone entry has no row to remove here.
            return run("DELETE FROM item_names WHERE item_id = ?1", [id.uuidString], in: db) == 1
        }
    }

    /// Names whose entry is not in the history are passed over.
    static func save(_ names: [UUID: String], inDatabaseAt url: URL) -> Bool {
        guard !names.isEmpty else { return true }
        return withDatabase(at: url) { db in
            transaction(in: db) { names.allSatisfy { write($1, for: $0, in: db) != nil } }
        } ?? false
    }

    // MARK: - Private

    /// Selects the entry rather than trusting the id, so a deleted one never gains a name.
    private static func write(_ name: String, for id: UUID, in db: OpaquePointer?) -> Int32? {
        run(
            """
            INSERT OR REPLACE INTO item_names(item_id, name) SELECT id, ?2 FROM items WHERE id = ?1
            """, [id.uuidString, name], in: db)
    }

    private static func transaction(in db: OpaquePointer?, _ body: () -> Bool) -> Bool {
        guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return false }
        guard sqlite3_exec(db, schema, nil, nil, nil) == SQLITE_OK, body(),
            sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK
        else {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            return false
        }
        return true
    }

    /// The rows changed, or nil when the statement failed.
    private static func run(_ sql: String, _ values: [String], in db: OpaquePointer?) -> Int32? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        for (index, value) in values.enumerated() {
            sqlite3_bind_text(stmt, Int32(index + 1), value, -1, SQLITE_TRANSIENT)
        }
        return sqlite3_step(stmt) == SQLITE_DONE ? sqlite3_changes(db) : nil
    }

    private static func rows(_ sql: String, in db: OpaquePointer?) -> [(String, String)]? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        var rows: [(String, String)] = []
        var status = sqlite3_step(stmt)
        while status == SQLITE_ROW {
            if let first = sqlite3_column_text(stmt, 0), let second = sqlite3_column_text(stmt, 1) {
                rows.append((String(cString: first), String(cString: second)))
            }
            status = sqlite3_step(stmt)
        }
        return status == SQLITE_DONE ? rows : nil
    }

    private static func withDatabase<T>(at url: URL, _ body: (OpaquePointer?) -> T?) -> T? {
        var db: OpaquePointer?
        defer { sqlite3_close_v2(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { return nil }
        sqlite3_busy_timeout(db, 5_000)
        return body(db)
    }
}
