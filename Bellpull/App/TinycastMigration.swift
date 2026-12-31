import Foundation
import OSLog
import SQLite3

/// Copies what Tinycast kept on this Mac to Bellpull's own places, once. Tinycast's own data is only
/// read. Temporary: `docs/migrations.md` says when this can go.
struct TinycastMigration {
    /// The named preference domains; a test passes its own.
    struct Preferences {
        var read: (String) -> [String: Any]?
        var write: ([String: Any], String) -> Void

        static var standard: Preferences {
            Preferences(
                read: UserDefaults.standard.persistentDomain(forName:),
                write: { values, domain in
                    UserDefaults.standard.setPersistentDomain(values, forName: domain)
                    UserDefaults.standard.synchronize()
                })
        }
    }

    /// Set once the copy is complete, so data the user deletes later doesn't come back.
    private static let doneKey = "tinycastMigrationDone"
    private static let logger = Logger(subsystem: "com.bellpull", category: "TinycastMigration")

    let source: String
    let target: String
    let library: URL
    let preferences: Preferences

    static var current: TinycastMigration? {
        guard let target = Bundle.main.bundleIdentifier, let source = source(of: target) else { return nil }
        return TinycastMigration(
            source: source, target: target,
            library: FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0],
            preferences: .standard)
    }

    /// The end-to-end build has none: its tests start from nothing.
    static func source(of bundleID: String?) -> String? {
        switch bundleID {
        case "com.cash.bellpull": "com.abueammar.tinycast"
        case "com.cash.bellpull.dev": "com.abueammar.tinycast.dev"
        default: nil
        }
    }

    var isNeeded: Bool {
        let files = FileManager.default
        guard files.fileExists(atPath: home(of: source).path),
            preferences.read(target)?[Self.doneKey] == nil
        else { return false }
        let here = home(of: target).path
        return !files.fileExists(atPath: here) || (try? files.contentsOfDirectory(atPath: here)) == []
    }

    /// Everything is prepared beside the new folder, which appears only once it is complete.
    func run() throws {
        let files = FileManager.default
        let staging = home(of: target + ".migrating")
        if files.fileExists(atPath: staging.path) { try files.removeItem(at: staging) }
        do {
            // A copied link would lead back to Tinycast's own files.
            try files.copyItem(at: home(of: source).resolvingSymlinksInPath(), to: staging)
            let paths = PathRewrite(source: source, target: target)
            try repointFiles(in: staging, paths: paths)
            try repointRows(
                in: staging.appending(path: "clipboard.sqlite3"), table: "items", column: "image_path",
                paths: paths)
            // Copied text that mentions the folder is content, unlike a copied file's path.
            try repointRows(
                in: staging.appending(path: "clipboard.sqlite3"), table: "items", column: "text",
                where: "kind = 'file'", paths: paths)
            try repointRows(
                in: staging.appending(path: "quicklinks.sqlite3"), table: "quicklinks", column: "link",
                paths: paths)

            let old = preferences.read(source).map(paths.rewriting(table:)) ?? [:]
            // The old value wins: what is here is from the system or an interrupted run.
            let merged = (preferences.read(target) ?? [:]).merging(old) { _, old in old }
            // Fails on a folder that holds anything, which is never replaced.
            rmdir(home(of: target).path)
            preferences.write(merged, target)
            try files.moveItem(at: staging, to: home(of: target))
        } catch {
            Self.logger.error("Copying failed: \(String(describing: error), privacy: .public)")
            try? files.removeItem(at: staging)
            throw error
        }
        var values = preferences.read(target) ?? [:]
        values[Self.doneKey] = true
        preferences.write(values, target)
    }

    private func home(of bundleID: String) -> URL {
        library.appending(path: "Application Support", directoryHint: .isDirectory)
            .appending(path: bundleID, directoryHint: .isDirectory)
    }

    // MARK: Paths

    /// Leaves out installed extensions, which are code, and folder sync's state, which holds hashes.
    private func repointFiles(in folder: URL, paths: PathRewrite) throws {
        let names = FileManager.default.enumerator(atPath: folder.path)
        while let name = names?.nextObject() as? String {
            if name == "raycast-extensions" || name == "FolderSync" { names?.skipDescendants() }
            guard name.hasSuffix(".json") else { continue }
            let file = folder.appending(path: name)
            guard let data = try? Data(contentsOf: file) else { continue }
            let repointed = paths.rewriting(json: data)
            guard repointed != data else { continue }
            let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions]
            try repointed.write(to: file, options: .atomic)
            if let permissions {
                try FileManager.default.setAttributes(
                    [.posixPermissions: permissions], ofItemAtPath: file.path)
            }
        }
    }

    /// A database that is broken or lacks the column stays as it was copied, for its feature to handle.
    private func repointRows(
        in database: URL, table: String, column: String, where condition: String = "1", paths: PathRewrite
    ) throws {
        // Through a link, SQLite would write to the file it leads to.
        guard (try? database.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        else { return }
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        var query: OpaquePointer?
        var update: OpaquePointer?
        defer {
            sqlite3_finalize(query)
            sqlite3_finalize(update)
        }
        guard sqlite3_open_v2(database.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
            sqlite3_prepare_v2(
                db, "SELECT rowid, \(column) FROM \(table) WHERE \(condition) AND \(column) LIKE ?1", -1,
                &query, nil) == SQLITE_OK,
            sqlite3_prepare_v2(
                db, "UPDATE \(table) SET \(column) = ?1 WHERE rowid = ?2", -1, &update, nil) == SQLITE_OK
        else { return try skipOrThrow(db, database) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(query, 1, "%\(source)%", -1, transient)
        var changes: [(row: Int64, value: String)] = []
        var step = sqlite3_step(query)
        while step == SQLITE_ROW {
            if let value = sqlite3_column_text(query, 1).map({ String(cString: $0) }) {
                let repointed = paths.rewriting(value)
                if repointed != value { changes.append((sqlite3_column_int64(query, 0), repointed)) }
            }
            step = sqlite3_step(query)
        }
        guard step == SQLITE_DONE else { return try skipOrThrow(db, database) }
        sqlite3_reset(query)

        guard !changes.isEmpty else { return }
        guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else {
            return try skipOrThrow(db, database)
        }
        // Closing without a commit rolls back.
        for change in changes {
            sqlite3_bind_text(update, 1, change.value, -1, transient)
            sqlite3_bind_int64(update, 2, change.row)
            guard sqlite3_step(update) == SQLITE_DONE else { return try skipOrThrow(db, database) }
            sqlite3_reset(update)
        }
        guard sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
            return try skipOrThrow(db, database)
        }
    }

    private func skipOrThrow(_ db: OpaquePointer?, _ database: URL) throws {
        let code = sqlite3_errcode(db)
        let name = database.lastPathComponent
        Self.logger.error("Repointing \(name, privacy: .public) failed with \(code, privacy: .public)")
        guard [SQLITE_ERROR, SQLITE_CORRUPT, SQLITE_NOTADB].contains(code) else {
            throw CocoaError(
                code == SQLITE_FULL ? .fileWriteOutOfSpace : .fileWriteUnknown,
                userInfo: [NSFilePathErrorKey: database.path])
        }
    }
}

extension TinycastMigration {
    /// A path into the old folder, however it is spelled: plain, shell-escaped, in JSON or in a URL.
    private struct PathRewrite {
        private let source: String
        private let expression: NSRegularExpression?
        private let template: String

        init(source: String, target: String) {
            self.source = source
            // The end keeps `<source>.beta`, another channel's folder, as it is.
            expression = try? NSRegularExpression(
                pattern: #"(Application(?: |%20|\\{1,2} )Support(?:\\?/|%2[Ff]))"#
                    + NSRegularExpression.escapedPattern(for: source) + "(?![A-Za-z0-9._-])")
            template = "$1" + NSRegularExpression.escapedTemplate(for: target)
        }

        func rewriting(_ text: String) -> String {
            guard let expression, text.contains(source) else { return text }
            return expression.stringByReplacingMatches(
                in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
        }

        func rewriting(table: [String: Any]) -> [String: Any] {
            Dictionary(
                table.map { (rewriting($0.key), rewriting(value: $0.value)) },
                uniquingKeysWith: { _, last in last })
        }

        private func rewriting(value: Any) -> Any {
            switch value {
            case let text as String: rewriting(text)
            case let data as Data: rewriting(json: data)
            case let list as [Any]: list.map(rewriting(value:))
            case let table as [String: Any]: rewriting(table: table)
            default: value
            }
        }

        /// JSON only: a binary property list would break when a path inside it changes length.
        func rewriting(json data: Data) -> Data {
            guard data.range(of: Data(source.utf8)) != nil,
                (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) != nil,
                let text = String(bytes: data, encoding: .utf8)
            else { return data }
            return Data(rewriting(text).utf8)
        }
    }
}
