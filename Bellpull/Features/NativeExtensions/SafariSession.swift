import BellpullKit
import Foundation

@MainActor
final class SafariSession {
    typealias Tab = SafariCommand.Tab
    typealias Item = SafariCommand.Item
    typealias Operation = SafariEnvironment.Operation

    enum Failure: LocalizedError {
        case changed, operation, menu, automation, access, disk, address, clipboard, empty, copy, data
        var errorDescription: String? {
            switch self {
            case .operation: String(localized: "Couldn’t complete the Safari action.")
            case .menu: String(localized: "The requested Safari menu item is unavailable.")
            case .changed: String(localized: "Safari tabs changed. Search again before continuing.")
            case .automation: String(localized: "Allow Bellpull to control Safari in System Settings → Privacy & Security → Automation.")
            case .access: String(localized: "Allow Accessibility and automation of Safari and System Events to use Safari menus.")
            case .disk: String(localized: "Allow Full Disk Access to read Safari files in System Settings → Privacy & Security.")
            case .address: String(localized: "This item is not an HTTP or HTTPS webpage.")
            case .clipboard: String(localized: "Copy a single HTTP or HTTPS address first.")
            case .empty: String(localized: "No Safari tab is available.")
            case .copy: String(localized: "Couldn’t copy to clipboard.")
            case .data: String(localized: "Couldn’t read Safari data.")
            }
        }
    }

    let environment: SafariEnvironment
    let store: NativeExtensionStore
    let storage: RaycastExtensionStorage
    let grant: UUID
    let command: SafariCommand
    let preview: Bool
    let options: [String: RaycastExtensionPreferenceValue]
    let update: (RaycastExtensionSessionState) -> Void
    let message: (String) -> Void
    let dismiss: () -> Void
    var work: Task<Void, Never>?
    var loadedTabs = false
    var tabFailure: Failure?
    var books: [Item]?
    var snapshot = [Tab]()
    var query = ""
    var filter = ""
    var items = [Item]()
    var revision = 0
    var busy = false

    init(environment: SafariEnvironment, store: NativeExtensionStore, grant: UUID,
         storage: RaycastExtensionStorage, command: SafariCommand,
         options: [String: RaycastExtensionPreferenceValue],
         update: @escaping (RaycastExtensionSessionState) -> Void, message: @escaping (String) -> Void,
         dismiss: @escaping () -> Void) {
        self.environment = environment
        self.store = store
        self.storage = storage
        self.grant = grant
        self.command = command
        self.options = options
        self.preview = options["safariAppIdentifier"] == .string("Safari Technology Preview")
        self.update = update
        self.message = message
        self.dismiss = dismiss
    }

    var valid: Bool { !Task.isCancelled && store.safariGrant == grant && store.canRunSafari() }

    func start(query: String) {
        self.query = query
        switch command {
        case .tabs, .all, .bookmarks, .reading, .history: search()
        default:
            work = Task { [weak self] in
                guard let self, valid else { return }
                do {
                    try await execute()
                    guard valid else { return }
                    update(.finished)
                } catch is CancellationError {
                    if valid { update(.finished) }
                } catch {
                    if valid { update(.failed(error.localizedDescription)) }
                }
            }
        }
    }

    var historyOnly = false

    func check(_ tabs: [Tab]) async throws {
        guard valid else { throw CancellationError() }
        let fresh = try await environment.tabs(preview)
        guard valid else { throw CancellationError() }
        guard fresh == tabs else { throw Failure.changed }
    }

    func perform(_ operation: Operation, checking tabs: [Tab] = []) async throws {
        if !tabs.isEmpty { try await check(tabs) }
        guard valid else { throw CancellationError() }
        try await environment.perform(preview, operation, tabs)
    }

    private func execute() async throws {
        switch command {
        case .window: return try await perform(.window)
        case .privateWindow: return try await perform(.privateWindow)
        case .reopen: return try await perform(.reopen)
        case .addClipboard:
            let url = try Self.webAddress(environment.clipboard() ?? "", allowBare: true)
            try await perform(.add(url))
            if valid { message(String(localized: "Added to Reading List")) }
            return
        default: break
        }
        let tabs = try await environment.tabs(preview)
        guard valid else { throw CancellationError() }
        guard let front = tabs.first?.window else { throw Failure.empty }
        let window = tabs.filter { $0.window == front }
        guard let current = window.first(where: \.current) else { throw Failure.empty }
        switch command {
        case .closeOthers:
            guard window.count > 1 else { return }
            guard await environment.confirm(current.title.isEmpty ? current.url : current.title, window.count - 1)
            else { throw CancellationError() }
            try await perform(.closeOthers(current), checking: tabs)
        case .duplicate: try await perform(.duplicate(current), checking: tabs)
        case .add:
            try await perform(.add(Self.webAddress(current.url)), checking: tabs)
            if valid { message(String(localized: "Added to Reading List")) }
        case .copyURL, .copyLink, .copyURLs, .copyLinks:
            let all = command == .copyURLs || command == .copyLinks
            let selected = (all ? window : [current]).filter { !$0.url.isEmpty }
            guard !selected.isEmpty else { throw Failure.empty }
            var title = current.title
            if command == .copyLink, !title.isEmpty, store.canSendSafariTitle() {
                let cleaned = await environment.clean(title)?.trimmingCharacters(in: .whitespacesAndNewlines)
                try await check(tabs)
                if store.canSendSafariTitle(), let cleaned, !cleaned.isEmpty { title = cleaned }
            }
            let values = selected.map { (all ? $0.title : title, $0.url) }
            try copy(values, links: command == .copyLink || command == .copyLinks, list: all)
        default: throw Failure.data
        }
    }

    static func webAddress(_ raw: String, allowBare: Bool = false) throws -> String {
        let failure: Failure = allowBare ? .clipboard : .address
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains(where: \.isNewline) else { throw failure }
        if allowBare && !value.lowercased().hasPrefix("https://") && !value.lowercased().hasPrefix("http://") {
            let host = value.prefix { !"/?#".contains($0) }.split(separator: "/").first?.lowercased() ?? ""
            guard !host.isEmpty, !host.contains(where: \.isWhitespace),
                  !host.contains(":") || host.range(of: #"^(?:[^:]+|\[::1\]):[0-9]+$"#, options: .regularExpression) != nil || host == "[::1]"
            else { throw failure }
            let local = host == "localhost" || host.hasPrefix("localhost:") || host.hasPrefix("127.") ||
                host.hasPrefix("[::1]") || host.hasSuffix(".localhost")
            guard local || host.contains(".") || host.range(of: #":\d+$"#, options: .regularExpression) != nil,
                  !host.contains("@") else { throw failure }
            value = (local ? "http://" : "https://") + value
        }
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host(), !host.isEmpty else { throw failure }
        return url.absoluteString
    }

    func copy(_ pairs: [(String, String)], links: Bool, list: Bool = false) throws {
        guard valid else { throw CancellationError() }
        func escape(_ s: String) -> String {
            s.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
                .replacing("\"", with: "&quot;").replacing("'", with: "&#39;")
        }
        var lines = [String](), anchors = [String]()
        for (title, url) in pairs {
            guard links else { lines.append(url); continue }
            let label = title.isEmpty ? url : title
            let markdown = label.replacing("\\", with: "\\\\").replacing("[", with: "\\[").replacing("]", with: "\\]")
            let target = url.replacing("(", with: "%28").replacing(")", with: "%29")
            lines.append((list ? "- " : "") + "[\(markdown)](\(target))")
            let anchor = "<a href=\"\(escape(url))\">\(escape(label))</a>"
            anchors.append(list ? "<li>\(anchor)</li>" : anchor)
        }
        let html = list ? "<ul>\(anchors.joined())</ul>" : anchors.joined()
        guard environment.copy(lines.joined(separator: "\n"), links ? html : nil) else { throw Failure.copy }
        message(String(localized: "Copied to Clipboard"))
    }
}

extension RaycastExtensionCommand {
    var safariTitle: String {
        switch name {
        case "cloud-tabs": String(localized: "Search Tabs")
        case "search-all": String(localized: "Search Tabs, Bookmarks and History")
        case "reading-list": String(localized: "Search Reading List")
        case "add-to-reading-list": String(localized: "Add to Reading List")
        case "add-clipboard-to-reading-list": String(localized: "Add Clipboard URL to Reading List")
        case "search-history": String(localized: "Search History")
        case "search-bookmarks": String(localized: "Search Bookmarks")
        case "copy-to-clipboard": String(localized: "Copy URL to Clipboard")
        case "copy-title-as-link-to-clipboard": String(localized: "Copy Title as Link to Clipboard")
        case "copy-all-tab-urls": String(localized: "Copy All Tab URLs to Clipboard")
        case "copy-all-tabs-as-links": String(localized: "Copy All Tabs as Links to Clipboard")
        case "close-other-tabs": String(localized: "Close Other Tabs")
        case "reopen-last-session": String(localized: "Reopen Last Session")
        case "new-window": String(localized: "New Window")
        case "new-private-window": String(localized: "New Private Window")
        case "duplicate-tab": String(localized: "Duplicate Tab")
        default: title
        }
    }
}
