import Foundation
import Testing

@testable import Tinycast

extension LauncherSuite {
    /// Editing an alias from the actions menu. The example numbers are the design's.
    @MainActor
    @Suite("Alias Editing")
    struct AliasCoordinatorTests {
        private let scratch: ScratchDirectory
        private let preferences: ScratchDefaults
        private let aliases: AliasStore
        private let visibility: VisibilityStore
        private let index: AppIndex
        private let history = CommandCatalog.makeEntry(.calculatorHistory)

        init() throws {
            scratch = try ScratchDirectory("alias-editing")
            preferences = try ScratchDefaults("alias-editing")
            aliases = AliasStore(defaults: preferences.defaults)
            visibility = VisibilityStore(defaults: preferences.defaults)
            index = AppIndex(
                ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
                aliases: aliases)
            // Publishes the slices; a new index is empty until the first one arrives.
            index.setWindowCommandsVisible(true)
        }

        private func coordinator(
            _ ask: @escaping (_ name: String, _ current: String) async -> String? = { _, _ in nil }
        ) -> AliasCoordinator {
            AliasCoordinator(aliases: aliases, appIndex: index, visibility: visibility, askAlias: ask)
        }

        private func saved(_ typed: String, for entry: AppEntry) async -> Bool {
            await coordinator { _, _ in typed }.editAlias(of: entry)
        }

        @Test("E2, E3: the action names what it does and the dialog starts from the alias")
        func theActionAndDialogFollowTheAlias() async {
            var asked: [[String]] = []
            let coordinator = coordinator {
                asked.append([$0, $1])
                return asked.count == 1 ? "zq" : ""
            }
            #expect(coordinator.actionTitle(for: history) == "Add Alias…")
            #expect(await coordinator.editAlias(of: history))
            #expect(aliases.alias(for: history.preferenceKey) == "zq")
            #expect(coordinator.actionTitle(for: history) == "Edit Alias…")
            #expect(await coordinator.editAlias(of: history))
            #expect(aliases.alias(for: history.preferenceKey) == nil)
            #expect(coordinator.actionTitle(for: history) == "Add Alias…")
            #expect(asked == [[history.name, ""], [history.name, "zq"]])
        }

        @Test("E4: cancelling keeps the alias")
        func cancellingKeepsTheAlias() async {
            aliases.setAlias("zq", for: history.preferenceKey)
            #expect(await coordinator().editAlias(of: history) == false)
            #expect(aliases.alias(for: history.preferenceKey) == "zq")
        }

        @Test(
            "E5: whitespace around the text goes and line breaks become one space",
            arguments: [
                (" my\nalias ", "my alias"), (" my\n\nalias ", "my alias"), ("my\r\nalias\n", "my alias"),
                ("my  alias", "my  alias"), (" \n ", nil), ("", nil)
            ] as [(String, String?)])
        func pastedTextIsTidied(_ typed: String, _ expected: String?) async {
            aliases.setAlias("old", for: history.preferenceKey)
            #expect(await saved(typed, for: history))
            #expect(aliases.alias(for: history.preferenceKey) == expected)
            // The search field collapses a pasted query by the same rule, so the two still match.
            let search = PaletteState()
            search.query = typed
            _ = search.collapseQueryLineBreaks()
            #expect(search.query.trimmingCharacters(in: .whitespacesAndNewlines) == expected ?? "")
        }

        @Test("E6: each kind keeps its own alias")
        func eachKindKeepsItsOwnAlias() async throws {
            let link = Quicklink(name: "Wiki", link: "https://example.com")
            index.setQuicklinks([link])
            let snippet = StoredSnippet(
                fileURL: scratch.url.appending(path: "greeting.md"),
                snippet: Snippet(name: "Greeting", text: "Hello"),
                sourceRevision: SnippetSourceRevision(content: "Hello"))
            index.updateSnippets([snippet])
            index.setRaycastCommands([
                AppEntry(
                    id: "raycast-extension:hello/greet", name: "Greet", url: scratch.url, bundleID: nil,
                    kind: .raycastCommand)
            ])
            index.setChatPresets([ChatPreset(name: "html comic", instructions: "Draw it as a comic.")])
            let kinds: [AppEntry.Kind] = [.quicklink, .snippet, .raycastCommand, .chatPreset]
            let entries = try kinds.map { kind in try #require(index.apps.first { $0.kind == kind }) }
            for (number, entry) in entries.enumerated() {
                #expect(coordinator().actionTitle(for: entry) == "Add Alias…")
                #expect(await saved("alias \(number)", for: entry))
            }
            #expect(
                aliases.aliases
                    == Dictionary(
                        uniqueKeysWithValues: entries.enumerated().map {
                            ($1.preferenceKey, "alias \($0)")
                        }))
        }

        @Test("E6, E8: two copies of an app share one alias, and either copy keeps it reachable")
        func copiesOfAnAppShareTheAlias() async throws {
            let copies = ["One", "Two"].map { scratch.url.appending(path: "\($0)/Sample.app") }
            for copy in copies { try writeApp(at: copy) }
            let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            settings.searchScopes = [scratch.url.path]
            index.start(settings: settings)
            await index.refresh()
            let rows = index.orderedResults(
                query: "Sample", visibility: visibility,
                favorites: FavoritesStore(defaults: preferences.defaults),
                hotKeys: HotKeyManager(defaults: preferences.defaults, center: FakeHotKeyCenter())
            ).entries.filter { $0.bundleID == Self.sampleID }
            try #require(rows.count == 2)

            #expect(await saved("mine", for: rows[0]))
            #expect(rows.map { coordinator().actionTitle(for: $0) } == ["Edit Alias…", "Edit Alias…"])

            let changed = await coordinator { [index] _, current in
                #expect(current == "mine")
                try? FileManager.default.removeItem(at: rows[1].url)
                await index.refresh()
                #expect(index.apps.filter { $0.bundleID == Self.sampleID }.map(\.id) == [rows[0].id])
                return "still"
            }.editAlias(of: rows[1])
            #expect(changed)
            #expect(aliases.alias(for: Self.sampleID) == "still")
        }

        @Test("E7: a meeting and a row outside root search have no action")
        func rowsNoAliasCanReachHaveNoAction() throws {
            let hidden = CustomCommand(name: "Deploy", command: "true", showsInRootSearch: false)
            index.setCustomCommands([hidden])
            let meeting = AppEntry(
                id: "meeting:1", name: "Review", url: scratch.url, bundleID: nil, kind: .meeting)
            index.setMeetings([meeting])
            let address = try #require(CommandCatalog.openInBrowser(for: "example.com"))
            for entry in [AppEntry(hidden), meeting, address] {
                #expect(coordinator().actionTitle(for: entry) == nil)
            }
            #expect(coordinator().actionTitle(for: history) != nil)
            visibility.setItemVisible(false, for: history)
            #expect(coordinator().actionTitle(for: history) == nil)
        }

        @Test("E8: nothing is stored for a row that went away while the dialog was up")
        func aRowThatWentAwayStoresNothing() async {
            let link = Quicklink(name: "Wiki", link: "https://example.com")
            index.setQuicklinks([link])
            let removed = await coordinator { [index] _, _ in
                index.setQuicklinks([])
                return "wiki"
            }.editAlias(of: AppEntry(link))
            let hidden = await coordinator { [visibility, history] _, _ in
                visibility.setItemVisible(false, for: history)
                return "zq"
            }.editAlias(of: history)
            #expect(!removed)
            #expect(!hidden)
            #expect(aliases.aliases.isEmpty)
        }

        @Test("E13: saving unchanged text keeps an alias that arrived meanwhile")
        func unchangedTextKeepsANewerAlias() async {
            aliases.setAlias("zq", for: history.preferenceKey)
            let changed = await coordinator { [aliases, history] _, current in
                aliases.setAlias("new", for: history.preferenceKey)
                return current
            }.editAlias(of: history)
            #expect(!changed)
            #expect(aliases.alias(for: history.preferenceKey) == "new")
        }

        private static let sampleID = "com.example.alias-sample"

        private func writeApp(at url: URL) throws {
            let contents = url.appending(path: "Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let info = [
                "CFBundleIdentifier": Self.sampleID, "CFBundleName": "Sample", "CFBundlePackageType": "APPL"
            ]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: contents.appending(path: "Info.plist"))
        }
    }
}
