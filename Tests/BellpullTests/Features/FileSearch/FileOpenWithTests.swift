import FileIndexing
import Foundation
import Testing

@testable import Tinycast

extension FileSearchSuite {
    @Suite("Open With and terminal")
    @MainActor
    struct FileOpenWithTests {
        private enum Event: Equatable {
            case hid
            case opened(String, in: String)
            case failed(String, String)
        }

        private struct Refused: LocalizedError {
            var errorDescription: String? { "The app refused." }
        }

        /// Everything outside the feature, recorded instead of done.
        @MainActor
        private final class Mac {
            let settings: AppSettings
            var installed: [OpenWithApp] = []
            var handlers: [URL] = []
            var preferred: URL?
            var bundleIDs: [URL: String] = [:]
            var refuses = false
            private(set) var events: [Event] = []
            private(set) var coordinator: FileOpenCoordinator!

            init(_ preferences: ScratchDefaults) {
                settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
                coordinator = FileOpenCoordinator(
                    settings: settings,
                    host: FileOpenCoordinator.Host(
                        installedApps: { [unowned self] in installed },
                        handlers: { [unowned self] _ in (handlers, preferred) },
                        bundleID: { [unowned self] in bundleIDs[$0] },
                        locateApp: { [unowned self] id in
                            bundleIDs.first { $0.value == id }?.key
                        },
                        hidePalette: { [unowned self] in events.append(.hid) },
                        open: { [unowned self] file, app in
                            if refuses { throw Refused() }
                            events.append(.opened(file.path, in: app.path))
                        },
                        showFailure: { [unowned self] file, message in
                            events.append(.failed(file.name, message))
                        }))
            }

            /// Installs an app; `indexed` when the launcher lists it too.
            func add(_ name: String, _ bundleID: String, indexed: Bool = true) -> URL {
                let url = URL(filePath: "/Applications/\(name).app")
                bundleIDs[url] = bundleID
                if indexed { installed.append(OpenWithApp(bundleID: bundleID, name: name, url: url)) }
                return url
            }

            func wait(for event: Event, sourceLocation: SourceLocation = #_sourceLocation) async {
                let deadline = ContinuousClock.now + .seconds(2)
                while !events.contains(event) {
                    guard ContinuousClock.now < deadline else {
                        Issue.record("Never happened; events: \(events)", sourceLocation: sourceLocation)
                        return
                    }
                    await Task.yield()
                }
            }
        }

        private let preferences: ScratchDefaults
        private let mac: Mac
        private let file = FileSearchResult(
            url: URL(filePath: "/Users/me/Dev/app/a.txt"), isDirectory: false,
            homeDirectory: URL(filePath: "/Users/me"))
        private let folder = FileSearchResult(
            url: URL(filePath: "/Users/me/Dev/app", directoryHint: .isDirectory), isDirectory: true,
            homeDirectory: URL(filePath: "/Users/me"))

        init() throws {
            preferences = try ScratchDefaults("open-with")
            mac = Mac(preferences)
        }

        private func app(_ name: String, _ bundleID: String?, in folder: String = "/Applications")
            -> OpenWithApp
        {
            OpenWithApp(bundleID: bundleID, name: name, url: URL(filePath: "\(folder)/\(name).app"))
        }

        @Test("E1: the default app leads, then the system's order, then the other installed apps")
        func order() {
            let ghostty = app("Ghostty", "ghostty")
            let textEdit = app("TextEdit", "textedit")
            let xcode = app("Xcode", "xcode")
            let apps = OpenWithApps(
                preferred: xcode, handlers: [textEdit, xcode], installed: [ghostty, textEdit, xcode])
            #expect(apps.suggested == [xcode, textEdit])
            #expect(apps.others == [ghostty])
        }

        @Test("E1: a default app the system leaves out of its list still leads")
        func unlistedDefault() {
            let xcode = app("Xcode", "xcode")
            let textEdit = app("TextEdit", "textedit")
            let apps = OpenWithApps(preferred: xcode, handlers: [textEdit], installed: [])
            #expect(apps.suggested == [xcode, textEdit])
        }

        @Test("E2: of several copies, the default one is listed, then the launcher's own")
        func copies() {
            let build = app("Capso", "capso", in: "/Users/me/build")
            let installed = app("Capso", "capso")
            let preview = app("Preview", "preview")
            let listed = OpenWithApps(
                preferred: preview, handlers: [preview, build, installed], installed: [installed, preview])
            #expect(listed.suggested == [preview, installed])
            #expect(listed.others == [])

            let chosen = OpenWithApps(
                preferred: build, handlers: [installed, build], installed: [installed])
            #expect(chosen.suggested == [build])
            #expect(chosen.others == [])

            let unindexed = OpenWithApps(
                preferred: nil, handlers: [build, app("Capso", "capso", in: "/Users/me/old")], installed: [])
            #expect(unindexed.suggested == [build])
        }

        @Test("E2: apps without a bundle ID are told apart by where they are")
        func withoutBundleID() {
            let one = app("One", nil)
            let two = app("Two", nil)
            let apps = OpenWithApps(preferred: one, handlers: [one, two], installed: [two])
            #expect(apps.suggested == [one, two])
            #expect(apps.others == [])
        }

        @Test("E3: a file no app claims lists every installed app, in one section")
        func unclaimed() throws {
            _ = mac.add("Ghostty", "ghostty")
            _ = mac.add("Xcode", "xcode")
            let menu = try openWithMenu(for: file)
            #expect(menu.items.map(\.title) == ["Ghostty", "Xcode"])
            #expect(menu.items.map(\.startsSection) == [false, false])
        }

        @Test("E1: the list names indexed apps as the launcher does, with a divider between its parts")
        func menu() throws {
            let textEdit = mac.add("TextEdit", "textedit")
            _ = mac.add("Ghostty", "ghostty")
            mac.installed[0] = OpenWithApp(bundleID: "textedit", name: "文字編輯", url: textEdit)
            let hidden = mac.add("Hidden", "hidden", indexed: false)
            mac.handlers = [textEdit, hidden]
            mac.preferred = hidden
            let menu = try openWithMenu(for: file)
            #expect(menu.items.map(\.title) == ["Hidden", "文字編輯", "Ghostty"])
            #expect(menu.items.map(\.startsSection) == [false, false, true])
        }

        @Test("With no app at all there is no list to open")
        func noApps() {
            #expect(!items(for: file).contains { $0.submenu != nil })
        }

        @Test("E4: the chosen app opens the file itself once the palette is gone")
        func opensInChosenApp() async throws {
            _ = mac.add("TextEdit", "textedit")
            try #require(openWithMenu(for: file).items.first).action()
            await mac.wait(for: .opened("/Users/me/Dev/app/a.txt", in: "/Applications/TextEdit.app"))
            #expect(mac.events.first == .hid)

            try #require(openWithMenu(for: folder).items.first).action()
            await mac.wait(for: .opened("/Users/me/Dev/app", in: "/Applications/TextEdit.app"))
        }

        @Test("E5: the terminal opens a folder, or the folder a file is in", arguments: [false, true])
        func opensInTerminal(isFolder: Bool) async {
            _ = mac.add("Terminal", FileOpenCoordinator.builtInTerminal)
            _ = mac.add("Ghostty", "ghostty")
            mac.settings.fileSearchTerminal = "ghostty"
            let result = isFolder ? folder : file
            #expect(FileOpenActions.perform(.openInTerminal, on: result, coordinator: mac.coordinator))
            await mac.wait(for: .opened("/Users/me/Dev/app", in: "/Applications/Ghostty.app"))
            #expect(mac.events.first == .hid)
        }

        @Test("E5: the row names the terminal and what it opens")
        func terminalTitles() {
            _ = mac.add("Ghostty", "ghostty")
            mac.settings.fileSearchTerminal = "ghostty"
            func title(_ result: FileSearchResult) -> String? {
                items(for: result).first { $0.shortcut == "⌘T" }?.title
            }
            #expect(title(folder) == String(localized: "Open in \("Ghostty")"))
            #expect(title(file) == String(localized: "Open Containing Folder in \("Ghostty")"))
            #expect(title(folder)?.contains("Ghostty") == true)
            #expect(title(folder) != title(file))
        }

        @Test("E6: a terminal missing from this Mac gives way to the built-in one and stays chosen")
        func missingTerminal() async {
            _ = mac.add("Terminal", FileOpenCoordinator.builtInTerminal)
            mac.settings.fileSearchTerminal = "gone"
            #expect(mac.coordinator.terminal?.name == "Terminal")
            #expect(FileOpenActions.perform(.openInTerminal, on: folder, coordinator: mac.coordinator))
            await mac.wait(for: .opened("/Users/me/Dev/app", in: "/Applications/Terminal.app"))
            #expect(mac.settings.fileSearchTerminal == "gone")
        }

        @Test("E7: ⌘O stands for the list of apps and no other chord does")
        func openWithChord() {
            _ = mac.add("TextEdit", "textedit")
            let row = items(for: file).first { $0.submenu != nil }
            #expect(row?.shortcut == "⌘O")
            #expect(FileOpenActions.submenu(for: .openInApp, on: file) == row?.submenu?.id)
            #expect(FileOpenActions.submenu(for: .openInTerminal, on: file) == nil)
            #expect(FileOpenActions.submenu(for: .quickLook, on: file) == nil)
            #expect(!FileOpenActions.perform(.quickLook, on: file, coordinator: mac.coordinator))
        }

        @Test("E8: on a row that is no file, ⌘O is left to the screen")
        func openWithChordElsewhere() {
            #expect(FileOpenActions.submenu(for: .openInApp, on: nil) == nil)
        }

        @Test("E11: an app shown in Chinese is found by its English name in either part of the list")
        func englishNames() throws {
            let textEdit = mac.add("TextEdit", "textedit")
            let preview = mac.add("Preview", "preview")
            mac.installed = [
                OpenWithApp(
                    bundleID: "textedit", name: "文字編輯", url: textEdit, alternateTitles: ["TextEdit"]),
                OpenWithApp(
                    bundleID: "preview", name: "預覽程式", url: preview, alternateTitles: ["Preview"])
            ]
            mac.handlers = [textEdit]
            let menu = try openWithMenu(for: file)
            func titles(_ query: String) -> [String] {
                menu.matching(ActionMenuSearchQuery(query)).content.items.map(\.title)
            }
            #expect(titles("textedit") == ["文字編輯"])
            #expect(titles("previ") == ["預覽程式"])
            #expect(titles("文字") == ["文字編輯"])
        }

        @Test("E11: an indexed app keeps the names the launcher finds it by, and no placeholder")
        func indexedNames() {
            let entry = AppEntry(
                id: "/Applications/Maps.app", name: "地圖", url: URL(filePath: "/Applications/Maps.app"),
                bundleID: "com.apple.Maps", kind: .application,
                alternateTitles: ["Maps", "ALTERNATE_NAME_1", "地圖"])
            #expect(
                OpenWithApp(entry)
                    == OpenWithApp(
                        bundleID: "com.apple.Maps", name: "地圖", url: entry.url, alternateTitles: ["Maps"]))
        }

        @Test("E5: the Chinese rows name the terminal as the design does")
        func chineseTitles() throws {
            let tables = try InterfaceTables()
            #expect(try tables.shown("Open in %@", "Ghostty") == "在 Ghostty 中打開")
            #expect(
                try tables.shown("Open Containing Folder in %@", "Ghostty") == "在 Ghostty 中打開所在資料夾")
        }

        @Test("E9: an app that can't open the file says why")
        func failure() async throws {
            _ = mac.add("TextEdit", "textedit")
            mac.refuses = true
            try #require(openWithMenu(for: file).items.first).action()
            await mac.wait(for: .failed("a.txt", "The app refused."))
        }

        @Test("E10: the built-in terminal until the user chooses, and the choice is kept")
        func terminalStored() {
            #expect(mac.settings.fileSearchTerminal == "com.apple.Terminal")
            mac.settings.fileSearchTerminal = "ghostty"
            #expect(
                AppSettings(defaults: preferences.defaults, domain: preferences.name).fileSearchTerminal
                    == "ghostty")
        }

        @Test("E10: a backup carries the terminal, and one without it changes nothing")
        func terminalBackup() throws {
            mac.settings.fileSearchTerminal = "ghostty"
            var exported = SettingsBackup()
            exported.settings = SettingsBackup.settingsData(from: mac.settings)
            let imported = try JSONDecoder().decode(
                SettingsBackup.self, from: JSONEncoder().encode(exported))
            let otherPreferences = try ScratchDefaults("open-with-import")
            let other = AppSettings(defaults: otherPreferences.defaults, domain: otherPreferences.name)
            _ = imported.applySettings(try #require(imported.settings), to: other)
            #expect(other.fileSearchTerminal == "ghostty")

            _ = SettingsBackup().applySettings(SettingsBackup.SettingsData(), to: other)
            #expect(other.fileSearchTerminal == "ghostty")
        }

        @Test("E10: the terminal reaches the other Macs")
        func terminalSync() async throws {
            #expect(SettingsFileKey(rawValue: "fileSearch.terminal") != nil)
            let macs = try await ThreeMacs.joined(syncsSettings: true)
            macs.at(10)
            macs.a.settings.fileSearchTerminal = "ghostty"
            try await macs.settle()
            for other in [macs.b, macs.c] {
                #expect(other.settings.fileSearchTerminal == "ghostty")
            }
        }

        private func items(for result: FileSearchResult) -> [PopoverMenuItem] {
            FileOpenActions.items(for: result, coordinator: mac.coordinator)
        }

        private func openWithMenu(for result: FileSearchResult) throws -> PopoverMenuContent {
            try #require(
                PopoverMenuContent(items: items(for: result)).submenu(at: [FileOpenActions.openWithID]))
        }
    }
}
