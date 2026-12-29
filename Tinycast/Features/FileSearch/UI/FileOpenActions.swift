import FileIndexing
import Foundation

/// The rows and chords that hand a file to another app, shared by File Search and the launcher's file rows.
@MainActor
enum FileOpenActions {
    static let openWithID = "open-with"

    static func items(for file: FileSearchResult, coordinator: FileOpenCoordinator) -> [PopoverMenuItem] {
        [openWith(file, coordinator), openInTerminal(file, coordinator)].compactMap { $0 }
    }

    private static func openWith(
        _ file: FileSearchResult, _ coordinator: FileOpenCoordinator
    ) -> PopoverMenuItem? {
        let apps = coordinator.apps(for: file)
        func rows(_ apps: [OpenWithApp], startsSection: Bool) -> [PopoverMenuItem] {
            apps.enumerated().map { index, app in
                var item = PopoverMenuItem(
                    title: app.name, icon: .file(path: app.url.path),
                    startsSection: startsSection && index == 0
                ) { coordinator.open(file, with: app) }
                item.searchTitles = app.alternateTitles
                return item
            }
        }
        let items =
            rows(apps.suggested, startsSection: false)
            + rows(apps.others, startsSection: !apps.suggested.isEmpty)
        guard !items.isEmpty else { return nil }
        return PopoverMenuItem(
            title: String(localized: "Open With"), icon: .symbol("arrow.up.forward.app"), shortcut: "⌘O",
            submenu: .init(id: openWithID, content: PopoverMenuContent(header: file.name, items: items)))
    }

    private static func openInTerminal(
        _ file: FileSearchResult, _ coordinator: FileOpenCoordinator
    ) -> PopoverMenuItem? {
        guard let terminal = coordinator.terminal else { return nil }
        return PopoverMenuItem(
            title: file.isDirectory
                ? String(localized: "Open in \(terminal.name)")
                : String(localized: "Open Containing Folder in \(terminal.name)"),
            icon: .file(path: terminal.url.path), shortcut: "⌘T"
        ) { coordinator.openInTerminal(file) }
    }

    /// The list a chord opens instead of acting; `file` is nil on a row that isn't one.
    static func submenu(for shortcut: PaletteShortcut, on file: FileSearchResult?) -> String? {
        file != nil && shortcut == .openInApp ? openWithID : nil
    }

    static func perform(
        _ shortcut: PaletteShortcut, on file: FileSearchResult, coordinator: FileOpenCoordinator
    ) -> Bool {
        guard shortcut == .openInTerminal else { return false }
        coordinator.openInTerminal(file)
        return true
    }
}
