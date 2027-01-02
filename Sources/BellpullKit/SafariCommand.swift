import Foundation
import SQLite3

public enum SafariCommand: String, Sendable, CaseIterable {
    case tabs = "cloud-tabs", all = "search-all", reading = "reading-list"
    case add = "add-to-reading-list", addClipboard = "add-clipboard-to-reading-list"
    case history = "search-history", bookmarks = "search-bookmarks"
    case copyURL = "copy-to-clipboard", copyLink = "copy-title-as-link-to-clipboard"
    case copyURLs = "copy-all-tab-urls", copyLinks = "copy-all-tabs-as-links"
    case closeOthers = "close-other-tabs", reopen = "reopen-last-session"
    case window = "new-window", privateWindow = "new-private-window", duplicate = "duplicate-tab"

    public var isView: Bool {
        switch self {
        case .tabs, .all, .bookmarks, .reading, .history: true
        default: false
        }
    }

    public struct Tab: Sendable, Equatable {
        public let window: Int
        public let index: Int
        public let current: Bool
        public let title: String
        public let url: String

        public init(window: Int, index: Int, current: Bool, title: String, url: String) {
            self.window = window
            self.index = index
            self.current = current
            self.title = title
            self.url = url
        }
    }

    public struct Item: Sendable, Equatable {
        public enum Source: Sendable, Equatable {
            case local(Tab), cloud(String), bookmark(String), reading(read: Bool), history
        }
        public let source: Source
        public let title: String
        public let url: String
        public let date: Date?
        public let detail: String

        public init(_ source: Source, title: String, url: String, date: Date? = nil, detail: String = "") {
            self.source = source
            self.title = title.isEmpty ? url : title
            self.url = url
            self.date = date
            self.detail = detail
        }

        public func matches(_ query: String, pinyin: Bool, fuzzy: Bool) -> Bool {
            rank(query, pinyin: pinyin, fuzzy: fuzzy) != nil
        }

        public func rank(_ query: String, pinyin: Bool, fuzzy: Bool) -> Int? {
            guard !query.isEmpty, title.lowercased() != query.lowercased() else { return 0 }
            var rank = 1
            let fields = [title, url, detail].map { $0.lowercased() }
            var latin: String?
            let matches = query.lowercased().split(whereSeparator: \.isWhitespace).allSatisfy { word in
                func found(_ field: String) -> Bool {
                    guard fuzzy, word.count >= 3 else { return false }
                    let span = word.count + max(1, word.count / 3)
                    for start in field.indices where field[start] == word.first {
                        var rest = field[start...].prefix(span).dropFirst()
                        if word.dropFirst().allSatisfy({ char in
                            guard let i = rest.firstIndex(of: char) else { return false }
                            rest = rest[rest.index(after: i)...]
                            return true
                        }) { rank = 2; return true }
                    }
                    return false
                }
                if fields.contains(where: { $0.contains(word) }) || fields.contains(where: found) { return true }
                guard pinyin, title.unicodeScalars.contains(where: { $0.properties.isIdeographic }) else { return false }
                if latin == nil {
                    latin = title.applyingTransform(.mandarinToLatin, reverse: false)?
                        .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                        .replacing(" ", with: "")
                }
                return latin?.contains(word) == true || found(latin ?? "")
            }
            return matches ? rank : nil
        }
    }

    public static func bookmarks(at file: URL, reading: Bool) throws -> [Item] {
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        guard let root = plist as? [String: Any], root["Children"] != nil else { throw CocoaError(.fileReadCorruptFile) }
        var items = [Item]()
        func visit(_ node: [String: Any], folder: String, inList: Bool) throws {
            try Task.checkCancellation()
            let title = node["Title"] as? String
            if let children = node["Children"] as? [[String: Any]] {
                let list = inList || title == "com.apple.ReadingList"
                if list && !reading { return }
                for child in children { try visit(child, folder: title ?? "", inList: list) }
                return
            }
            guard inList == reading, let url = node["URLString"] as? String else { return }
            let label = (node["URIDictionary"] as? [String: Any])?["title"] as? String ?? ""
            if reading {
                let meta = node["ReadingList"] as? [String: Any]
                let local = node["ReadingListNonSync"] as? [String: Any]
                items.append(Item(.reading(read: meta?["DateLastViewed"] is Date),
                    title: local?["Title"] as? String ?? label, url: url,
                    date: meta?["DateAdded"] as? Date, detail: meta?["PreviewText"] as? String ?? ""))
            } else if node["WebBookmarkType"] as? String == "WebBookmarkTypeLeaf" {
                items.append(Item(.bookmark(folder), title: title ?? label, url: url))
            }
        }
        try visit(root, folder: "", inList: false)
        return reading ? items.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) } : items
    }

    /// Match after reading so fuzzy and pinyin searches can reach older visits too.
    public static func database(at file: URL, cloud: Bool, query: String, pinyin: Bool, fuzzy: Bool) throws -> [Item] {
        _ = try FileManager.default.attributesOfItem(atPath: file.path)
        var db: OpaquePointer?
        func failure() -> CocoaError {
            let denied = sqlite3_errcode(db) == SQLITE_AUTH || [EPERM, EACCES].contains(sqlite3_system_errno(db))
            return CocoaError(denied ? .fileReadNoPermission : .fileReadUnknown)
        }
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(file.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw failure()
        }
        let sql = cloud ? """
            SELECT t.title, t.url, d.device_name FROM cloud_tabs t
            JOIN cloud_tab_devices d ON d.device_uuid = t.device_uuid
            """ : """
            SELECT v.title, i.url, v.visit_time FROM history_visits v
            JOIN history_items i ON i.id = v.history_item ORDER BY v.visit_time DESC
            """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw failure() }
        func text(_ column: Int32) -> String {
            sqlite3_column_text(stmt, column).map { String(cString: $0) } ?? ""
        }
        var bestRank = [String: Int]()
        var buckets = Array(repeating: [Item](), count: 3)
        while true {
            try Task.checkCancellation()
            let step = sqlite3_step(stmt)
            if step == SQLITE_DONE {
                let sorted = buckets.enumerated().flatMap { rank, rows in
                    rows.filter { cloud || bestRank[$0.url] == rank }
                }
                return cloud ? sorted : Array(sorted.prefix(100))
            }
            guard step == SQLITE_ROW else { throw failure() }
            let url = text(1)
            guard !url.isEmpty, cloud || bestRank[url] != 0 else { continue }
            let item = Item(cloud ? .cloud(text(2)) : .history, title: text(0), url: url,
                date: cloud ? nil : Date(timeIntervalSinceReferenceDate: sqlite3_column_double(stmt, 2)))
            guard let rank = item.rank(query, pinyin: pinyin, fuzzy: fuzzy) else { continue }
            if !cloud {
                guard rank < bestRank[url, default: 3], buckets[rank].count < 100 else { continue }
                bestRank[url] = rank
            }
            buckets[rank].append(item)
            if !cloud && buckets[0].count == 100 { return buckets[0] }
        }
    }
}
