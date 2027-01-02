import SQLite3
import BellpullKit
import Foundation
import Testing
@testable import Bellpull

@MainActor
struct SafariCommandTests {
    // E14
    @Test func independentApproval() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("safari-native")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        manager.syncNativeApprovals(store)
        #expect(manager.extensionNamed("safari") == nil)
        try store.approveSafari(true)
        store.reload()
        manager.syncNativeApprovals(store)
        let owner = try #require(manager.extensionNamed("safari"))
        let scopedURL = try #require(URL(string: "raycast://extensions/@acme/safari/cloud-tabs"))
        let scoped = try #require(RaycastExtensionDeepLink.parse(url: scopedURL))
        #expect(!manager.targetsSafari(scoped))
        #expect(manager.resolve(scoped) == nil)
        #expect(owner.manifest.commands.count == 16)
        for command in owner.manifest.commands {
            let url = try #require(URL(string: "raycast://extensions/loris/safari/\(command.name)"))
            let link = try #require(RaycastExtensionDeepLink.parse(url: url))
            #expect(manager.resolve(link)?.1.name == command.name)
            #expect(owner.bundleURL(for: command) == nil)
        }
        try store.approveSafari(false)
        store.reload()
        manager.syncNativeApprovals(store)
        #expect(manager.extensionNamed("safari") == nil)
    }

    // E15
    @Test func searchBoundaries() throws {
        let item = SafariCommand.Item(.history, title: "", url: "https://netflix.com/browse/my-list")
        #expect(!item.matches("news", pinyin: false, fuzzy: true))
        #expect(try SafariSession.webAddress("example.test/login?next=https://a.test", allowBare: true) == "https://example.test/login?next=https://a.test")
        #expect(throws: (any Error).self) { try SafariSession.webAddress("javascript:alert(1)", allowBare: true) }
    }

    @Test func plistAndFilter() throws {
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "Bookmarks.plist")
        let leaf: [String: Any] = ["WebBookmarkType": "WebBookmarkTypeLeaf", "URLString": "https://example.test",
            "URIDictionary": ["title": "台灣新聞"]]
        var article = leaf
        article["ReadingList"] = ["DateLastViewed": Date(), "PreviewText": "local"]
        article["ReadingListNonSync"] = ["Title": "Read me"]
        let folders = [["Title": "News", "Children": [leaf]], ["Title": "com.apple.ReadingList", "Children": [article]]]
        try PropertyListSerialization.data(fromPropertyList: ["Children": folders], format: .binary, options: 0).write(to: file)
        let books = try SafariCommand.bookmarks(at: file, reading: false)
        try #require(books.count == 1)
        #expect(books[0].source == .bookmark("News"))
        #expect(books[0].matches("taiwan", pinyin: true, fuzzy: false))
        #expect(!books[0].matches("taiwan", pinyin: false, fuzzy: true))
        #expect(books[0].matches("exmple", pinyin: false, fuzzy: true))
        #expect(!books[0].matches("exmple", pinyin: false, fuzzy: false))
        let reading = try SafariCommand.bookmarks(at: file, reading: true)
        #expect(reading.map(\.title) == ["Read me"])
        #expect(reading.first?.source == .reading(read: true))
    }

    @Test func isolatedDatabases() throws {
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "fixture.db")
        var db: OpaquePointer?
        try #require(sqlite3_open(file.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE cloud_tab_devices(device_uuid,device_name);
        CREATE TABLE cloud_tabs(device_uuid,title,url);
        INSERT INTO cloud_tab_devices VALUES ('1','Tablet');
        INSERT INTO cloud_tabs VALUES ('1','Remote','https://remote.test');
        CREATE TABLE history_items(id,url);
        CREATE TABLE history_visits(history_item,title,visit_time);
        INSERT INTO history_items VALUES (1,'https://history.test');
        INSERT INTO history_visits VALUES (1,'old',100),(1,'New title',200);
        """
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        func read(_ cloud: Bool, _ query: String) throws -> [SafariCommand.Item] {
            try SafariCommand.database(at: file, cloud: cloud, query: query, pinyin: false, fuzzy: false)
        }
        try #require(sqlite3_exec(db, """
        INSERT INTO history_visits VALUES (1,'Inbox',10),(1,'(3) Inbox',20),(1,'Inbox',5);
        INSERT INTO history_items VALUES (2,'https://another.test');
        INSERT INTO history_visits VALUES (2,'Inbox note',30);
        """, nil, nil, nil) == SQLITE_OK)
        let inbox = try read(false, "Inbox")
        #expect(inbox.map(\.title) == ["Inbox", "Inbox note"])
        #expect(inbox.first?.date == Date(timeIntervalSinceReferenceDate: 10))
        #expect(try read(false, "old").first?.title == "old")
        #expect(try read(true, "").first?.source == .cloud("Tablet"))
        #expect(try read(false, "new history").map(\.title) == ["New title"])
        #expect(try read(false, "' OR 1=1").isEmpty)
        #expect(throws: (any Error).self) {
            try SafariCommand.database(at: scratch.url.appending(path: "missing"), cloud: true,
                                       query: "", pinyin: false, fuzzy: false)
        }
    }

    // E16, E17
    @Test func commandsAndPrivacy() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("safari-actions")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try store.approveSafari(true)
        manager.syncNativeApprovals(store)
        let owner = try #require(manager.extensionNamed("safari"))
        #expect(Set(owner.manifest.commands.map(\.name)) == Set(SafariCommand.allCases.map(\.rawValue)))
        let first = SafariCommand.Tab(window: 7, index: 1, current: true, title: "Title & more", url: "https://a.test")
        let second = SafariCommand.Tab(window: 7, index: 2, current: false, title: "B", url: "https://b.test")
        let other = SafariCommand.Tab(window: 8, index: 1, current: true, title: "C", url: "https://c.test")
        var snapshot = [first, second, other]
        var operations = [SafariEnvironment.Operation]()
        var text = "", html: String?
        var titles = [String]()
        @MainActor final class Inputs {
            var clipboard = "example.test"
            var change = false
            var accepted = false
        }
        let inputs = Inputs()
        manager.safariEnvironment = SafariEnvironment(library: scratch.url, tabs: { _ in snapshot },
            perform: { _, operation, _ in operations.append(operation) }, clipboard: { inputs.clipboard },
            copy: { text = $0; html = $1; return true }, clean: { titles.append($0); return "Clean" },
            confirm: { title, count in
                #expect(title == first.title && count == 1)
                if inputs.change { snapshot.removeFirst() }
                return inputs.accepted
            })
        func run(_ kind: SafariCommand) async throws {
            guard let command = owner.command(named: kind.rawValue) else { throw SafariSession.Failure.data }
            await manager.run(owner, command: command)
            let deadline = ContinuousClock.now + .seconds(4)
            while manager.state == .launching && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            try #require(manager.state != .launching)
        }
        try await run(.copyURL)
        #expect(text == first.url)
        try await run(.copyURLs)
        #expect(text == "https://a.test\nhttps://b.test")
        try await run(.copyLinks)
        #expect(text == "- [Title & more](https://a.test)\n- [B](https://b.test)")
        #expect(html?.contains("Title &amp; more") == true)
        manager.storage.setPreference(extension: "safari", key: "cleanUpTitleWithAI", value: .bool(true))
        try await run(.copyLink)
        #expect(titles.isEmpty)
        #expect(text == "[Title & more](https://a.test)")
        try store.allowSafariAI(true)
        try await run(.copyLink)
        #expect(titles == [first.title])
        #expect(text == "[Clean](https://a.test)")
        manager.safariEnvironment?.clean = { _ in nil }
        try await run(.copyLink)
        #expect(text == "[Title & more](https://a.test)")
        try await run(.addClipboard)
        #expect(operations == [.add("https://example.test")])
        inputs.clipboard = "javascript:alert(1)"
        try await run(.addClipboard)
        #expect(operations.count == 1)
        operations = []
        for kind in [SafariCommand.add, .window, .privateWindow, .reopen, .duplicate] { try await run(kind) }
        #expect(operations == [.add(first.url), .window, .privateWindow, .reopen, .duplicate(first)])
        operations = []
        try await run(.closeOthers)
        #expect(operations.isEmpty)
        inputs.accepted = true
        try await run(.closeOthers)
        #expect(operations == [.closeOthers(first)])
        inputs.change = true
        try await run(.closeOthers)
        #expect(operations == [.closeOthers(first)])
        snapshot = [first, second, other]
        manager.safariEnvironment?.confirm = { _, _ in
            snapshot = [other, first, second]
            return true
        }
        try await run(.closeOthers)
        #expect(operations == [.closeOthers(first)])
        snapshot = [first, second, other]
        manager.safariEnvironment?.confirm = { _, _ in
            try? store.approveSafari(false)
            manager.syncNativeApprovals(store)
            return true
        }
        try await run(.closeOthers)
        #expect(operations == [.closeOthers(first)])
        #expect(!store.canRunSafari())
        try store.approveSafari(true)
        manager.syncNativeApprovals(store)
        try store.allowSafariAI(true)
        text = "untouched"
        manager.safariEnvironment?.clean = { _ in
            try? store.approveSafari(false)
            manager.syncNativeApprovals(store)
            return "ignored"
        }
        try await run(.copyLink)
        #expect(!store.canRunSafari())
        #expect(text == "untouched")
        try store.approveSafari(true)
        #expect(!store.canSendSafariTitle())
    }

    // E15
    @Test func nativeSearchAndStaleActions() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("safari-search")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        try store.approveSafari(true)
        manager.syncNativeApprovals(store)
        let owner = try #require(manager.extensionNamed("safari"))
        let dir = scratch.url.appending(path: "Safari")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let leaf = ["Title": "Saved", "URLString": "https://saved.test", "WebBookmarkType": "WebBookmarkTypeLeaf"]
        var read: [String: Any] = leaf
        read["ReadingList"] = ["DateLastViewed": Date()]
        read["ReadingListNonSync"] = ["Title": "Done"]
        let folders: [[String: Any]] = [
            ["Title": "Folder", "Children": [leaf]],
            ["Title": "Other", "Children": Array(repeating: leaf, count: 7)],
            ["Title": "com.apple.ReadingList", "Children": [leaf, read]]
        ]
        let plist = ["Children": folders]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: dir.appending(path: "Bookmarks.plist"))
        let tab = SafariCommand.Tab(window: 4, index: 1, current: true, title: "Local", url: "https://a.test")
        @MainActor final class Browser {
            var tabs = [SafariCommand.Tab]()
            var denied = false
            var reads = 0
        }
        let browser = Browser()
        browser.tabs = [tab]
        var effects = [SafariEnvironment.Operation]()
        manager.safariEnvironment = SafariEnvironment(library: scratch.url, tabs: { _ in
            browser.reads += 1
            if browser.denied { throw SafariSession.Failure.automation }
            return browser.tabs
        }, perform: { _, op, _ in effects.append(op) }, clipboard: { nil }, copy: { _, _ in true },
        clean: { _ in Issue.record("Unexpected AI"); return nil }, confirm: { _, _ in false })
        func screen(_ kind: SafariCommand, _ query: String = "") async throws -> RaycastExtensionScreen {
            guard let command = owner.command(named: kind.rawValue) else { throw SafariSession.Failure.data }
            await manager.run(owner, command: command, fallbackText: query)
            try await wait { manager.state != .launching }
            guard case .rendered(let tree) = manager.state else { throw SafariSession.Failure.data }
            return RaycastExtensionScreen(tree: tree, query: "")
        }
        var list = try await screen(.all)
        #expect(list.items.contains { $0.node.string("title") == "Local" })
        #expect(!list.items.contains { $0.node.string("title") == "Saved" })
        list = try await screen(.all, "test")
        #expect(list.items.contains { $0.node.string("title") == "Saved" })
        #expect(list.items.contains { $0.node.string("subtitle") == SafariSession.Failure.data.localizedDescription })
        browser.denied = true
        list = try await screen(.all, "test")
        #expect(list.items.contains { $0.node.string("title") == "Saved" })
        #expect(list.items.contains { $0.node.string("subtitle") == SafariSession.Failure.automation.localizedDescription })
        browser.denied = false
        manager.dispatch(handler: "query", arguments: ["Local"])
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("title") == "Local"
        }
        list = try await screen(.reading)
        #expect(list.root?.children.map { $0.string("title") } == [String(localized: "Unread"), String(localized: "Read")])
        #expect(list.items.last?.node.string("title") == "Done")
        manager.storage.setPreference(extension: "safari", key: "hideReadItems", value: .bool(true))
        #expect(try await screen(.reading).items.count == 1)
        #expect(try await screen(.history).items.first?.node.string("subtitle") == SafariSession.Failure.data.localizedDescription)
        list = try await screen(.bookmarks)
        manager.dispatch(handler: "filter", arguments: ["Folder"])
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.count == 1
        }
        guard case .rendered(let filtered) = manager.state else { throw SafariSession.Failure.data }
        list = RaycastExtensionScreen(tree: filtered, query: "")
        let colors = RaycastExtensionScreen.actions(in: list.actionPanel(forItemAt: 0))
        let green = try #require(colors.first { $0.handler?.hasSuffix(":Green") == true }?.handler)
        manager.dispatch(handler: green)
        try await wait { manager.storage.localStorageValue(extension: "safari", key: "bookmarkTagColor") != nil }
        browser.denied = false
        let cloud = scratch.url.appending(path: "Containers/com.apple.Safari/Data/Library/Safari/CloudTabs.db")
        try FileManager.default.createDirectory(at: cloud.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        try #require(sqlite3_open(cloud.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE cloud_tab_devices(device_uuid,device_name);
        CREATE TABLE cloud_tabs(device_uuid,title,url);
        INSERT INTO cloud_tab_devices VALUES ('1','Tablet');
        INSERT INTO cloud_tabs VALUES ('1','Remote','https://remote.test');
        CREATE TABLE history_items(id,url);
        CREATE TABLE history_visits(history_item,title,visit_time);
        WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<12)
        INSERT INTO history_items SELECT i,'https://history.test/'||i FROM n;
        INSERT INTO history_visits SELECT id,'Visit',id FROM history_items;
        """
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        try FileManager.default.copyItem(at: cloud, to: dir.appending(path: "History.db"))
        list = try await screen(.tabs)
        #expect(list.items.contains { $0.node.string("title") == "Remote" })
        browser.tabs = Array(repeating: tab, count: 9)
        manager.storage.setPreference(extension: "safari", key: "fallbackSearchType", value: .string("searchHistory"))
        list = try await screen(.all, "test")
        let titles = list.items.compactMap { $0.node.string("title") }
        #expect(titles.filter { $0 == "Local" }.count == 6)
        #expect(titles.filter { $0 == "Saved" }.count == 6)
        #expect(titles.filter { $0 == "Visit" }.count == 8)
        let fallback = try #require(RaycastExtensionScreen.actions(in: list.actionPanel(forItemAt: list.items.count - 1)).first?.handler)
        manager.dispatch(handler: fallback)
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.count == 12
        }
        browser.denied = true
        list = try await screen(.all, "test")
        let handlers = list.items.indices.compactMap { index in
            RaycastExtensionScreen.actions(in: list.actionPanel(forItemAt: index))
                .first { $0.handler?.hasSuffix(":fallback") == true }?.handler
        }
        let deniedFallback = try #require(handlers.first)
        let readsBeforeHistory = browser.reads
        manager.dispatch(handler: deniedFallback)
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.count == 12
        }
        #expect(browser.reads == readsBeforeHistory)
        manager.dispatch(handler: "query", arguments: ["history.test/12"])
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            let results = RaycastExtensionScreen(tree: tree, query: "").items
            return results.count == 1 && results.first?.node.string("subtitle") == "https://history.test/12"
        }
        #expect(browser.reads == readsBeforeHistory)
        browser.denied = false
        browser.tabs = Array(repeating: SafariCommand.Tab(window: 4, index: 1, current: true, title: "Remote mirror", url: tab.url), count: 9)
        list = try await screen(.all, "Remote")
        #expect(list.items.contains { $0.node.string("title") == "Remote" })
        browser.tabs = [tab]
        manager.storage.setPreference(extension: "safari", key: "areRemoteTabsUsed", value: .bool(false))
        list = try await screen(.tabs)
        #expect(list.items.count == 1)
        let reads = browser.reads
        manager.dispatch(handler: "query", arguments: ["zzzzz"])
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.first?.node.string("subtitle") == "zzzzz"
        }
        #expect(browser.reads == reads)
        list = try await screen(.tabs)
        let select = try #require(RaycastExtensionScreen.actions(in: list.actionPanel(forItemAt: 0)).first?.handler)
        manager.dispatch(handler: select)
        try await wait { effects == [.select(tab)] }
        effects = []
        list = try await screen(.tabs)
        let actions = RaycastExtensionScreen.actions(in: list.actionPanel(forItemAt: 0))
        let close = try #require(actions.first { $0.handler?.hasSuffix(":close") == true }?.handler)
        browser.tabs = []
        manager.dispatch(handler: close)
        try await wait {
            guard case .rendered(let tree) = manager.state else { return false }
            return RaycastExtensionScreen(tree: tree, query: "").items.isEmpty
        }
        #expect(effects.isEmpty)
        try store.approveSafari(false)
        manager.syncNativeApprovals(store)
        #expect(manager.state == .idle)
    }

    private func wait(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    @Test func corruptStorageSurvivesEdits() throws {
        let scratch = try ScratchDirectory()
        let storage = RaycastExtensionStorage(directory: scratch.url)
        let file = scratch.url.appending(path: "safari.json")
        let original = Data("damaged".utf8)
        try original.write(to: file)
        storage.setPreference(extension: "safari", key: "enablePinyin", value: .bool(true))
        storage.setLocalStorage(extension: "safari", key: "bookmarkTagColor", value: .string("{}"))
        storage.flush()
        #expect(try Data(contentsOf: file) == original)
    }

    // E15, E16
    @Test func reopenMenuTitles() {
        let source = SafariAutomation.script(preview: false, operation: .reopen)
        for title in ["Reopen All Windows from Last Session", "重新打開上一次連線時段的所有視窗", "重新開啟上一次連線時段的所有視窗"] {
            #expect(source.contains(title))
        }
    }

    @Test func automationFailures() {
        #expect(SafariAutomation.failure(-1719, operation: .reopen) == .menu)
        #expect(SafariAutomation.failure(-1712, operation: nil) == .data)
        #expect(SafariAutomation.failure(-1719, operation: .window) == .changed)
        #expect(SafariAutomation.failure(-1743, operation: nil) == .automation)
        #expect(SafariAutomation.failure(-1743, operation: .privateWindow) == .access)
        #expect(SafariAutomation.failure(-25211, operation: .reopen) == .access)
        #expect(SafariAutomation.failure(-1712, operation: .window) == .operation)
    }

    @Test func automationSyntax() throws {
        let tab = SafariCommand.Tab(window: 1, index: 1, current: true, title: "", url: "")
        let operations: [SafariEnvironment.Operation?] = [
            nil, .add("test"), .window, .privateWindow, .reopen, .duplicate(tab), .select(tab),
            .close(tab), .closeOthers(tab), .search("test"), .open("test"), .openWindow("test")
        ]
        for operation in operations {
            let source = SafariAutomation.script(preview: false, operation: operation)
            let script = try #require(NSAppleScript(source: source))
            var error: NSDictionary?
            let success = script.compileAndReturnError(&error)
            #expect(success, "\(String(describing: operation)): \(String(describing: error))")
        }
    }
}
