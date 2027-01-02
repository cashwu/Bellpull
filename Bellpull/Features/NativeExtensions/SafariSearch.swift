import BellpullKit
import Foundation

extension SafariSession {
    func search(debounce: Bool = false) {
        guard valid else { return }
        revision += 1
        let generation = revision
        work?.cancel()
        busy = false
        work = Task { [weak self] in
            guard let self, valid else { return }
            if debounce {
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            }
            if !historyOnly && !loadedTabs && (command == .tabs || command == .all) {
                do {
                    let fresh = try await environment.tabs(preview)
                    guard valid else { return }
                    snapshot = fresh
                    tabFailure = nil
                } catch {
                    guard valid else { return }
                    snapshot = []
                    tabFailure = error as? Failure ?? .data
                }
                loadedTabs = tabFailure == nil
            }
            guard valid else { return }
            let request = SafariSearch(
                library: environment.library, preview: preview, command: historyOnly ? .history : command,
                query: query, filter: filter, pinyin: options["enablePinyin"] == .bool(true),
                fuzzy: options["enableFuzzySearch"] != .bool(false),
                remote: options["areRemoteTabsUsed"] != .bool(false),
                grouped: options["groupByStatus"] != .bool(false), unread: options["hideReadItems"] == .bool(true),
                fallbackHistory: options["fallbackSearchType"] == .string("searchHistory"),
                colors: (try? colors()) ?? [:], generation: generation)
            do {
                let result = try await request.render(local: snapshot, failure: tabFailure, cached: books)
                guard valid, revision == generation else { return }
                books = result.2
                items = result.0
                update(.rendered(result.1))
            } catch {
                if valid { update(.failed(error.localizedDescription)) }
            }
        }
    }

    private func colors() throws -> [String: String] {
        guard let value = storage.localStorageValue(extension: "safari", key: "bookmarkTagColor") else { return [:] }
        guard case .string(let json) = value else { throw Failure.data }
        return try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
    }

    func dispatch(_ handler: String, arguments: [Any]) {
        guard valid else { return }
        if handler == "query" || handler == "filter" {
            guard let value = arguments.first as? String else { return }
            if handler == "query" { query = value } else { filter = value }
            search(debounce: handler == "query")
            return
        }
        let parts = handler.split(separator: ":")
        guard !busy, parts.count == 3, Int(parts[0]) == revision, let index = Int(parts[1]) else { return }
        let action = String(parts[2])
        busy = true
        work = Task { [weak self] in
            guard let self, valid else { return }
            defer { if !Task.isCancelled { busy = false } }
            do {
                if action == "fallback" {
                    if options["fallbackSearchType"] == .string("searchHistory") {
                        historyOnly = true
                        filter = ""
                        search()
                        return
                    }
                    try await perform(.search(query))
                } else {
                    guard items.indices.contains(index) else { return }
                    let item = items[index]
                    if case .local = item.source, action != "open", action != "close" { try await check(snapshot) }
                    switch action {
                    case "open":
                        if case .local(let tab) = item.source {
                            try await perform(.select(tab), checking: snapshot)
                        } else { try await perform(.open(Self.webAddress(item.url))) }
                    case "window": try await perform(.openWindow(Self.webAddress(item.url)))
                    case "close":
                        guard case .local(let tab) = item.source else { return }
                        try await perform(.close(tab), checking: snapshot)
                        loadedTabs = false
                        search()
                        return
                    case "url", "title", "link":
                        try copy([(item.title, action == "title" ? item.title : item.url)], links: action == "link")
                    case "quick": environment.quicklink(item.title, try Self.webAddress(item.url)); return
                    default:
                        guard case .bookmark(let folder) = item.source, SafariSearch.colors.contains(action) else { return }
                        var saved = try colors()
                        saved[folder] = action
                        let json = String(decoding: try JSONEncoder().encode(saved), as: UTF8.self)
                        storage.setLocalStorage(extension: "safari", key: "bookmarkTagColor", value: .string(json))
                        storage.flush()
                        search()
                        return
                    }
                }
                if valid { dismiss() }
            } catch {
                guard valid else { return }
                message(error.localizedDescription)
                if error as? Failure == .changed {
                    loadedTabs = false
                    search()
                }
            }
        }
    }
}

private struct SafariSearch: Sendable {
    typealias Item = SafariCommand.Item
    typealias Node = RaycastRenderNode
    typealias Value = RaycastRenderValue
    static let colors = ["Default", "Green", "Magenta", "Orange", "Purple", "Red", "Yellow", "PrimaryText", "SecondaryText"]
    let library: URL
    let preview: Bool
    let command: SafariCommand
    let query, filter: String
    let pinyin, fuzzy, remote, grouped, unread, fallbackHistory: Bool
    let colors: [String: String]
    let generation: Int

    @concurrent func render(local: [SafariCommand.Tab], failure: SafariSession.Failure?, cached: [Item]?)
        async throws -> ([Item], RaycastRenderTree, [Item]?) {
        var books = cached
        let base = library.appending(path: preview ? "SafariTechnologyPreview" : "Safari")
        let reading = command == .reading
        let limited = command == .all && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        var items = [Item](), nodes = [Node](), errors = [Node]()
        var filters = [String]()
        var serial = 1
        func id() -> Int { serial += 1; return serial }
        func section(_ name: String, _ rows: [Item]) {
            guard !rows.isEmpty else { return }
            let children = rows.map { item in
                let index = items.count
                items.append(item)
                return row(item, index: index, id: id)
            }
            nodes.append(Node(id: id(), type: "List.Section", props: ["title": .string(name)], children: children))
        }
        func problem(_ title: String, _ error: Error) {
            let failure: SafariSession.Failure
            if let issue = error as? SafariSession.Failure { failure = issue }
            else if (error as? CocoaError)?.code == .fileReadNoPermission { failure = .disk }
            else if let posix = error as? POSIXError, [.EPERM, .EACCES].contains(posix.code) { failure = .disk }
            else { failure = .data }
            errors.append(Node(id: id(), type: "List.Item", props: [
                "title": .string(title), "subtitle": .string(failure.localizedDescription)]))
        }
        func ranked(_ rows: [Item]) throws -> [Item] {
            var buckets = Array(repeating: [Item](), count: 3)
            for item in rows {
                try Task.checkCancellation()
                if let rank = item.rank(query, pinyin: pinyin, fuzzy: fuzzy) { buckets[rank].append(item) }
            }
            return buckets.flatMap { $0 }
        }
        if command == .tabs || command == .all {
            let name = String(localized: "Local Tabs")
            if let failure { problem(name, failure) }
            var tabs = local.map { Item(.local($0), title: $0.title, url: $0.url) }
            if remote {
                do {
                    let file = library.appending(path: "Containers/com.apple.Safari/Data/Library/Safari/CloudTabs.db")
                    let cloud = try SafariCommand.database(at: file, cloud: true, query: query, pinyin: pinyin, fuzzy: fuzzy)
                    let device = Host.current().localizedName
                    tabs += cloud.filter {
                        if case .cloud(let name) = $0.source { return name != device }
                        return false
                    }
                } catch CocoaError.fileReadNoSuchFile {
                    // Safari creates this database only when iCloud tabs are available.
                } catch { problem(String(localized: "iCloud Tabs"), error) }
            }
            let rankedTabs = try ranked(tabs)
            let visible = limited ? Array(rankedTabs.prefix(6)) : rankedTabs
            section(name, visible.filter { if case .local = $0.source { true } else { false } })
            var groups = [String: [Item]]()
            for item in visible {
                if case .cloud(let device) = item.source { groups[device, default: []].append(item) }
            }
            for key in groups.keys.sorted() { section(key, groups[key] ?? []) }
        }
        try Task.checkCancellation()
        if reading || command == .bookmarks || limited {
            let title = reading ? String(localized: "Reading List") : String(localized: "Bookmarks")
            do {
                let file = library.appending(path: "Safari/Bookmarks.plist")
                if books == nil { books = try SafariCommand.bookmarks(at: file, reading: reading) }
                let filtered = try ranked((books ?? []).filter { item in
                    try Task.checkCancellation()
                    switch item.source {
                    case .bookmark(let folder):
                        if command == .bookmarks {
                            if !folder.isEmpty { filters.append(folder) }
                            if !filter.isEmpty && folder != filter { return false }
                        }
                    case .reading(true) where unread: return false
                    default: break
                    }
                    return true
                })
                if reading && grouped {
                    section(String(localized: "Unread"), filtered.filter { $0.source == .reading(read: false) })
                    section(String(localized: "Read"), filtered.filter { $0.source == .reading(read: true) })
                } else { section(title, limited ? Array(filtered.prefix(6)) : filtered) }
            } catch { problem(title, error) }
        }
        try Task.checkCancellation()
        if command == .history || limited {
            let name = String(localized: "History")
            do {
                let history = try SafariCommand.database(at: base.appending(path: "History.db"), cloud: false,
                    query: query, pinyin: pinyin, fuzzy: fuzzy)
                section(name, limited ? Array(history.prefix(8)) : history)
            } catch { problem(name, error) }
        }
        var props: [String: Value] = ["filtering": .bool(false), "onSearchTextChange": .handler("query")]
        if !filters.isEmpty {
            let choices = ([""] + Set(filters).sorted()).map { folder in
                Node(id: id(), type: "List.Dropdown.Item", props: [
                    "value": .string(folder), "title": .string(folder.isEmpty ? String(localized: "All Folders") : folder)])
            }
            props["searchBarAccessory"] = .node(Node(id: id(), type: "List.Dropdown",
                props: ["value": .string(filter), "onChange": .handler("filter")], children: choices))
        }
        if !query.isEmpty && (command == .tabs || command == .all) {
            let label = fallbackHistory ? String(localized: "Search History") : String(localized: "Search in Safari")
            let action = Node(id: id(), type: "Action", props: ["title": .string(label), "onAction": .handler("\(generation):0:fallback")])
            nodes.append(Node(id: id(), type: "List.Item", props: ["title": .string(label), "subtitle": .string(query),
                "actions": .node(Node(id: id(), type: "ActionPanel", children: [action]))]))
        }
        let root = Node(id: 1, type: "List", props: props, children: nodes + errors)
        return (items, RaycastRenderTree(root: root), books)
    }

    private func row(_ item: Item, index: Int, id: () -> Int) -> Node {
        func action(_ name: String, _ title: String) -> Node {
            var props: [String: Value] = ["title": .string(title), "onAction": .handler("\(generation):\(index):\(name)")]
            if name == "close" {
                props["style"] = .string("destructive")
                props["shortcut"] = .object(["key": .string("x"), "modifiers": .array([.string("ctrl")])])
            }
            return Node(id: id(), type: "Action", props: props)
        }
        var actions = [action("open", String(localized: "Open in Safari"))]
        if case .local = item.source {
            actions.append(action("close", String(localized: "Close Tab")))
        } else {
            actions.append(action("window", String(localized: "Open in New Window")))
        }
        actions += [action("url", String(localized: "Copy URL")), action("title", String(localized: "Copy Title")),
                    action("link", String(localized: "Copy Markdown Link")), action("quick", String(localized: "Create Quicklink"))]
        var props: [String: Value] = ["title": .string(item.title), "subtitle": .string(item.url)]
        if case .bookmark(let folder) = item.source {
            let color = colors[folder] ?? "Default"
            props["accessories"] = .array([.object(["tag": .object([
                "value": .string(folder), "color": .string("raycast-" + color.replacing("Text", with: "-text").lowercased())])])])
            let labels = [String(localized: "Default Color"), String(localized: "Green"), String(localized: "Magenta"),
                String(localized: "Orange"), String(localized: "Purple"), String(localized: "Red"), String(localized: "Yellow"),
                String(localized: "Primary Text"), String(localized: "Secondary Text")]
            let choices = zip(Self.colors, labels).map { action($0, $1) }
            actions.append(Node(id: id(), type: "ActionPanel.Section",
                props: ["title": .string(String(localized: "Folder Tag Color"))], children: choices))
        } else if let date = item.date {
            props["accessories"] = .array([.object(["date": .date(date)])])
        }
        props["actions"] = .node(Node(id: id(), type: "ActionPanel", children: actions))
        return Node(id: id(), type: "List.Item", props: props)
    }
}
