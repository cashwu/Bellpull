import AppKit
import FileIndexing

/// Opens a found file in an app of the user's choice, or its folder in their terminal.
@MainActor
final class FileOpenCoordinator {
    struct Host {
        var installedApps: @MainActor () -> [OpenWithApp]
        /// The apps the system says can open a file, and the one it opens it with.
        var handlers: @MainActor (URL) -> (all: [URL], preferred: URL?)
        var bundleID: @MainActor (URL) -> String?
        var locateApp: @MainActor (_ bundleID: String) -> URL?
        var hidePalette: @MainActor () -> Void
        var open: @MainActor (_ file: URL, _ app: URL) async throws -> Void
        var showFailure: @MainActor (_ file: FileSearchResult, _ message: String) async -> Void
    }

    static let builtInTerminal = "com.apple.Terminal"

    private let settings: AppSettings
    private let host: Host

    init(settings: AppSettings, host: Host) {
        self.settings = settings
        self.host = host
    }

    func apps(for file: FileSearchResult) -> OpenWithApps {
        let installed = host.installedApps()
        let handlers = host.handlers(file.url)
        return OpenWithApps(
            preferred: handlers.preferred.map { app(at: $0, installed: installed) },
            handlers: handlers.all.map { app(at: $0, installed: installed) }, installed: installed)
    }

    /// The chosen terminal, or the built-in one on a Mac that doesn't have it.
    var terminal: OpenWithApp? {
        for bundleID in [settings.fileSearchTerminal, Self.builtInTerminal] {
            guard let url = host.locateApp(bundleID) else { continue }
            return app(at: url, installed: host.installedApps())
        }
        return nil
    }

    func open(_ file: FileSearchResult, with app: OpenWithApp) {
        open(file, at: file.url, in: app)
    }

    func openInTerminal(_ file: FileSearchResult) {
        guard let terminal else { return }
        open(file, at: file.isDirectory ? file.url : file.url.deletingLastPathComponent(), in: terminal)
    }

    private func open(_ file: FileSearchResult, at url: URL, in app: OpenWithApp) {
        host.hidePalette()
        Task {
            do {
                try await host.open(url, app.url)
            } catch {
                await host.showFailure(file, error.localizedDescription)
            }
        }
    }

    /// The launcher's own entry when it has one, whose name is the app's localized one.
    private func app(at url: URL, installed: [OpenWithApp]) -> OpenWithApp {
        installed.first { $0.url.path == url.path }
            ?? OpenWithApp(
                bundleID: host.bundleID(url), name: url.deletingPathExtension().lastPathComponent, url: url)
    }
}

extension OpenWithApp {
    init(_ entry: AppEntry) {
        self.init(
            bundleID: entry.bundleID, name: entry.name, url: entry.url,
            alternateTitles: EntryNaming.usable(entry.alternateTitles, rejecting: [entry.name]))
    }
}

extension FileOpenCoordinator.Host {
    init(core: AppCore) {
        self.init(
            installedApps: { [unowned core] in
                core.appIndex.apps.filter { $0.kind == .application }.map(OpenWithApp.init)
            },
            handlers: {
                (
                    NSWorkspace.shared.urlsForApplications(toOpen: $0),
                    NSWorkspace.shared.urlForApplication(toOpen: $0)
                )
            },
            bundleID: { Bundle(url: $0)?.bundleIdentifier },
            locateApp: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
            hidePalette: { [unowned core] in core.paletteCoordinator.hidePalette(restoreFocus: false) },
            open: { try await AppLauncher.open($0, in: $1) },
            showFailure: { [unowned core] file, message in
                await core.showNotice(
                    title: String(localized: "Couldn’t Open \(file.name)"), message: message,
                    symbol: file.isDirectory ? "folder" : "doc", tone: .danger)
            })
    }
}
