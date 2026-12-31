import AppKit

/// Asks before it ends a running Tinycast, and again after a failure. Part of `TinycastMigration`.
@MainActor
struct TinycastMigrationSession {
    var isSourceRunning: () -> Bool
    /// Returns whether it is gone.
    var quitSource: () async -> Bool
    var migrate: () throws -> Void
    var asksToQuitSource: () async -> Bool
    /// Given the error, or nil when Tinycast didn't quit.
    var asksToRetry: ((any Error)?) async -> Bool

    /// Returns whether the data is here now.
    func run() async -> Bool {
        var mayQuitSource = false
        while true {
            if isSourceRunning() {
                if !mayQuitSource { mayQuitSource = await asksToQuitSource() }
                guard mayQuitSource else { return false }
                guard await quitSource() else {
                    guard await asksToRetry(nil) else { return false }
                    continue
                }
            }
            // One opened from here on is asked about again.
            mayQuitSource = false
            do {
                try migrate()
                return true
            } catch {
                guard await asksToRetry(error) else { return false }
            }
        }
    }
}

/// The app that runs in place of Bellpull while there is something to ask.
@MainActor
final class TinycastMigrationApp: NSObject, NSApplicationDelegate {
    private static let quitTimeout: Duration = .seconds(10)

    private let migration: TinycastMigration
    private lazy var dialogs = DialogController(settings: AppSettings(), onPresentationChanged: { _ in })

    private init(_ migration: TinycastMigration) {
        self.migration = migration
    }

    /// Before anything reads or writes Bellpull's own data. Doesn't return when it had to ask: what
    /// follows is a new launch or none.
    static func runIfNeeded() {
        guard let migration = TinycastMigration.current, migration.isNeeded else { return }
        if runningApplications(of: migration).isEmpty, (try? migration.run()) != nil { return }
        // The questions are in the language Tinycast was set to.
        if let languages = migration.preferences.read(migration.source)?["AppleLanguages"] {
            UserDefaults.standard.set(languages, forKey: "AppleLanguages")
        }
        AppSettings.pinLanguage()
        let delegate = TinycastMigrationApp(migration)
        withExtendedLifetime(delegate) {
            NSApplication.shared.delegate = delegate
            NSApplication.shared.run()
        }
        exit(0)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Task {
            if await session.run() { RelaunchRunner.relaunchAfterExit(Bundle.main.bundleURL) }
            NSApp.terminate(nil)
        }
    }

    private var session: TinycastMigrationSession {
        let migration = migration
        let name =
            Self.runningApplications(of: migration).lazy.compactMap(\.localizedName).first ?? "Tinycast"
        let quitTitle = String(localized: "Quit \(Bundle.main.appDisplayName)")
        return TinycastMigrationSession(
            isSourceRunning: { !Self.runningApplications(of: migration).isEmpty },
            quitSource: { await Self.quit(migration) },
            migrate: migration.run,
            asksToQuitSource: { [dialogs] in
                await dialogs.confirm(
                    title: String(localized: "Quit \(name) to copy its data?"),
                    message: String(
                        localized:
                            "Bellpull starts with a copy of your settings and data from \(name). The originals stay where they are."
                    ),
                    symbol: "square.and.arrow.down.on.square", tone: .neutral,
                    confirmTitle: String(localized: "Quit \(name) and Continue"), confirmRole: .standard,
                    dismissTitle: quitTitle)
            },
            asksToRetry: { [dialogs] error in
                await dialogs.confirm(
                    title: String(localized: "Couldn't copy the data from \(name)"),
                    message: error?.localizedDescription ?? String(localized: "\(name) is still running."),
                    symbol: "exclamationmark.triangle", tone: .danger,
                    confirmTitle: String(localized: "Try Again"), confirmRole: .standard,
                    dismissTitle: quitTitle)
            })
    }

    /// Its Settings window is a process of its own, with the same identifier.
    private static func runningApplications(of migration: TinycastMigration) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: migration.source)
    }

    private static func quit(_ migration: TinycastMigration) async -> Bool {
        for app in runningApplications(of: migration) { app.terminate() }
        let deadline = ContinuousClock.now + quitTimeout
        while !runningApplications(of: migration).isEmpty {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }
}
