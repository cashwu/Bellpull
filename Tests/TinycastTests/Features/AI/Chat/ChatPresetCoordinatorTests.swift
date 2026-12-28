import AppKit
import SwiftUI
import Synchronization
import Testing

@testable import Tinycast

extension AISuite {
    /// Presets called from the launcher. The example numbers are the design's.
    @MainActor
    @Suite("Chat Presets in the Launcher", .timeLimit(.minutes(1)))
    struct ChatPresetCoordinatorTests {
        private nonisolated static let sonnet = AIModelSelection.claude(model: "sonnet", effort: "high")
        private nonisolated static let codex = AIModelSelection.codex(model: "gpt-5", effort: nil)

        // MARK: Rows

        @Test("E2: presets are rows only while AI is on, and keep their aliases")
        func rowsFollowTheAISwitch() throws {
            let mac = try Mac()
            let comic = try mac.save("html comic")
            mac.aliases.setAlias("comic", for: comic.entryID)
            #expect(mac.found("comic").first == comic.entryID)
            mac.isEnabled = false
            mac.coordinator.applyPresence()
            #expect(mac.rows.isEmpty)
            #expect(!mac.found("comic").contains(comic.entryID))
            mac.isEnabled = true
            mac.coordinator.applyPresence()
            #expect(mac.found("comic").first == comic.entryID)
        }

        @Test("R1: a presets file that won't read leaves no rows")
        func anUnreadableFileLeavesNoRows() throws {
            let mac = try Mac()
            try mac.save("html comic")
            try #require(mac.rows.count == 1)
            try Data("not JSON".utf8).write(to: mac.file)
            mac.presets.load()
            mac.coordinator.applyPresence()
            #expect(mac.rows.isEmpty)
        }

        @Test("E3: adding, renaming and deleting a preset each reach the launcher at once")
        func rowsFollowEveryEdit() throws {
            let mac = try Mac()
            var comic = try mac.save("html comic")
            #expect(mac.rows.map(\.name) == ["html comic"])
            comic.name = "manga"
            comic.iconSymbol = "book"
            try mac.presets.update(comic)
            #expect(mac.rows.map(\.name) == ["manga"])
            #expect(mac.rows.map(\.symbolName) == ["book"])
            #expect(mac.found("manga").first == comic.entryID)
            try mac.presets.remove(id: comic.id)
            #expect(mac.rows.isEmpty)
        }

        @Test("E4: the category name lists every preset, and Suggestions never do")
        func theCategoryListsPresetsAndSuggestionsDoNot() throws {
            let mac = try Mac()
            let saved = try ["html comic", "Reviewer"].map { try mac.save($0) }
            for _ in 1...20 { mac.ranking.visit(itemKey: saved[0].entryID, query: nil) }
            #expect(Set(mac.found("chat presets")) == Set(saved.map(\.entryID)))
            let launcher = mac.results("")
            let suggested = launcher.entries.prefix(launcher.suggestionCount)
            #expect(!suggested.isEmpty)
            #expect(!suggested.contains { $0.kind == .chatPreset })
            #expect(launcher.entries.count { $0.kind == .chatPreset } == 2)
        }

        @Test("R1: presets sit between Quick Actions and Commands")
        func presetsFollowQuickActions() throws {
            let mac = try Mac()
            try mac.save("html comic")
            let kinds = mac.index.apps.map(\.kind)
            let preset = try #require(kinds.firstIndex(of: .chatPreset))
            #expect(kinds[preset - 1] == .quickAction)
            #expect(kinds[preset + 1] == .command)
        }

        // MARK: Deleting

        @Test("E5: deleting a preset takes its alias, favourite and ranking")
        func deletingClearsWhatPointedAtIt() throws {
            let mac = try Mac()
            let (comic, kept) = (try mac.save("html comic"), try mac.save("Reviewer"))
            for preset in [comic, kept] { mac.point(at: preset) }
            mac.chats.window.usePreset(comic)
            mac.coordinator.remove(id: comic.id)
            #expect(mac.presets.presets == [kept])
            #expect(mac.rows.map(\.id) == [kept.entryID])
            #expect(!mac.isPointedAt(comic))
            #expect(mac.hasAll(of: kept))
            #expect(mac.chats.window.session.preset == nil)
            #expect(mac.reports.isEmpty)
        }

        @Test("E5: a delete that can't be written keeps everything and says so")
        func aFailedDeleteKeepsEverything() throws {
            let mac = try Mac()
            let comic = try mac.save("html comic")
            mac.point(at: comic)
            mac.chats.window.usePreset(comic)
            let files = FileManager.default
            let folder = mac.file.deletingLastPathComponent().path
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
            defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }
            mac.coordinator.remove(id: comic.id)
            #expect(mac.presets.presets == [comic])
            #expect(mac.rows.map(\.id) == [comic.entryID])
            #expect(mac.hasAll(of: comic))
            #expect(mac.chats.window.session.preset?.presetID == comic.id)
            #expect(mac.reports == [ChatPresetError.storageUnavailable.localizedDescription])
        }

        // MARK: Starting a chat

        @Test("E6: a chat still answering makes way and finishes in the background")
        func anAnsweringChatFinishesInTheBackground() async throws {
            let mac = try Mac()
            let comic = try mac.save("html comic", model: Self.sonnet)
            let stalled = AIChatTests.StalledProvider()
            let answering = mac.chats.window
            answering.send("Quick question", using: stalled)
            answering.draft = "half a line"
            mac.coordinator.startChat(presetID: comic.id)
            #expect(mac.shown == [.window])
            #expect(mac.chats.window !== answering)
            #expect(mac.chats.window.session.preset == comic.stamp)
            #expect(mac.chats.window.session.model == Self.sonnet)
            #expect(mac.chats.window.session.messages.isEmpty, "nothing is sent")
            #expect(mac.chats.window.draft.isEmpty)
            #expect(answering.isStreaming)
            stalled.finishAll()
            await AIChatTests.settled(answering)
            #expect(mac.history.conversation(id: answering.session.id) != nil)
        }

        @Test("E7: an empty chat takes the preset and keeps its file and unsent line")
        func anEmptyChatKeepsWhatItHeld() throws {
            let mac = try Mac()
            let tools = ChatToolScope(isEnabled: true, excluded: ["files"])
            let comic = try mac.save("html comic", model: Self.sonnet, toolScope: tools)
            let empty = mac.chats.window
            empty.usePreset(try mac.save("Reviewer"))
            empty.attach(AIChatTests.image(1))
            empty.draft = "abc"
            mac.coordinator.startChat(presetID: comic.id)
            #expect(mac.shown == [.window])
            #expect(mac.chats.window === empty)
            #expect(empty.session.preset == comic.stamp)
            #expect(empty.session.model == Self.sonnet)
            #expect(empty.toolScope == tools)
            #expect(empty.pendingAttachments.count == 1)
            #expect(empty.draft == "abc")
        }

        @Test("E8: a preset that would run on Apple Intelligence opens nothing", arguments: [nil, sonnet])
        func appleIntelligenceIsRefused(_ model: AIModelSelection?) throws {
            // With Claude off, naming it falls back to the default as naming nothing does.
            let mac = try Mac(appleIntelligence: true)
            try #require(mac.settings.defaultModel == .appleIntelligence)
            mac.expectRefusal(of: try mac.save("html comic", model: model))
        }

        /// The HUD is one line of limited width and cuts the end off, so the advice leads.
        @Test("R13: the refusal is readable in the HUD, in both languages")
        func theRefusalFitsTheHUD() throws {
            let mac = try Mac(appleIntelligence: true)
            mac.coordinator.startChat(presetID: try mac.save("html comic").id)
            let english = try #require(mac.reports.first)
            let key = english.replacing("html comic", with: "%@")
            let chinese = try InterfaceTables().shown(key)
            try #require(chinese != key)
            for message in [english, chinese.replacing("%@", with: "html comic")] {
                #expect(message.contains("Apple Intelligence"))
                #expect(!message.hasPrefix("“html comic”") && !message.hasPrefix("「html comic」"))
                let hud = NSHostingView(rootView: MessageHUDView(message: message, accessory: .tone(.danger)))
                let widest = NSHostingView(
                    rootView: MessageHUDView(message: message + message, accessory: .tone(.danger)))
                #expect(hud.fittingSize.width < widest.fittingSize.width, "\(message) is cut off")
            }
        }

        @Test("A preset has no shortcut and no deep link to copy")
        func aPresetHasNoShortcutOrDeepLink() {
            let row = AppEntry(ChatPreset(name: "html comic", instructions: "Draw."))
            #expect(row.hotKeyAction == nil)
            #expect(DeepLink.url(forEntryID: row.id, scheme: "tinycast") == nil)
        }

        @Test("E8: a default first found at the call is judged too")
        func aDefaultFoundAtTheCallIsJudged() throws {
            let available = Availability()
            let mac = try Mac(appleIntelligence: false, available: available)
            try #require(mac.settings.defaultModel == nil)
            available.set(true)
            mac.expectRefusal(of: try mac.save("html comic"))
        }

        @Test("R13: Apple Intelligence as the default is no reason to refuse a preset with its own model")
        func aPresetsOwnModelIsJudgedNotTheDefault() throws {
            let mac = try Mac(appleIntelligence: true)
            mac.settings.enabledInstalledProviders = [.claude]
            mac.coordinator.startChat(presetID: try mac.save("html comic", model: Self.sonnet).id)
            #expect(mac.shown == [.window])
            #expect(mac.reports.isEmpty)
        }

        @Test("E9: a preset whose service is off opens on the default model")
        func anUnreachableModelFallsBack() throws {
            let mac = try Mac()
            mac.settings.enabledInstalledProviders = [.codex]
            mac.settings.select(Self.codex)
            let comic = try mac.save("html comic", model: Self.sonnet)
            mac.coordinator.startChat(presetID: comic.id)
            #expect(mac.shown == [.window])
            #expect(mac.reports.isEmpty)
            #expect(mac.chats.window.session.preset == comic.stamp)
            #expect(mac.settings.effectiveModel(for: mac.chats.window.session.model) == Self.codex)
        }

        @Test("R14: with no model at all the chat still opens")
        func noModelStillOpens() throws {
            let mac = try Mac()
            try #require(mac.settings.defaultModel == nil)
            mac.coordinator.startChat(presetID: try mac.save("html comic").id)
            #expect(mac.shown == [.window])
            #expect(mac.reports.isEmpty)
        }

        @Test("R14: a model is used while its route offers it, and the default otherwise")
        func aModelIsUsedWhileItsRouteOffersIt() throws {
            let mac = try Mac()
            let connection = UUID()
            mac.settings.save(AIConnection(id: connection, name: "Local", models: ["m"]))
            mac.settings.enabledInstalledProviders = [.codex]
            mac.settings.select(Self.codex)
            let offered = AIModelSelection.api(connection: connection, model: "m", effort: nil)
            let gone = AIModelSelection.api(connection: connection, model: "gone", effort: nil)
            #expect(mac.settings.effectiveModel(for: offered) == offered)
            #expect(mac.settings.effectiveModel(for: gone) == Self.codex)
            #expect(mac.settings.effectiveModel(for: .appleIntelligence) == .appleIntelligence)
            #expect(mac.settings.effectiveModel(for: Self.sonnet) == Self.codex)
            #expect(mac.settings.effectiveModel(for: nil) == Self.codex)
            mac.settings.enabledInstalledProviders = [.codex, .claude]
            #expect(mac.settings.effectiveModel(for: Self.sonnet) == Self.sonnet)
        }

        @Test("A preset deleted before the call, or called with AI off, opens nothing")
        func aMissingPresetOpensNothing() throws {
            let mac = try Mac()
            let comic = try mac.save("html comic")
            mac.isEnabled = false
            mac.coordinator.startChat(presetID: comic.id)
            mac.isEnabled = true
            mac.coordinator.startChat(presetID: UUID())
            #expect(mac.shown.isEmpty)
            #expect(mac.chats.window.session.preset == nil)
        }
    }
}

extension AISuite.ChatPresetCoordinatorTests {
    /// Whether the on-device model can answer, which may change while Tinycast runs.
    final class Availability: Sendable {
        private let value = Mutex(false)

        func set(_ available: Bool) { value.withLock { $0 = available } }
        func get() -> Bool { value.withLock { $0 } }
    }

    /// The launcher, the chats and the stores behind them, wired as `AppCore` wires them.
    @MainActor
    final class Mac {
        private let folder: ScratchDirectory
        private let preferences: ScratchDefaults
        private let visibility: VisibilityStore
        private let hotKeys: HotKeyManager
        let history: ChatHistoryStore
        let presets: ChatPresetStore
        let chats: AIChatSurfacesState
        let index: AppIndex
        let aliases: AliasStore
        let favorites: FavoritesStore
        let ranking: LauncherRankingStore
        let settings: AISettingsStore
        private(set) var coordinator: ChatPresetCoordinator!
        var isEnabled = true
        private(set) var shown: [ChatPreset.Surface] = []
        private(set) var reports: [String] = []

        init(appleIntelligence: Bool = false, available: Availability = Availability()) throws {
            available.set(appleIntelligence)
            folder = try ScratchDirectory("chat-preset-launcher")
            preferences = try ScratchDefaults("chat-preset-launcher")
            let defaults = preferences.defaults
            visibility = VisibilityStore(defaults: defaults)
            hotKeys = HotKeyManager(defaults: defaults, center: FakeHotKeyCenter())
            history = ChatHistoryStore(directory: folder.url)
            chats = AIChatSurfacesState(history: history)
            aliases = AliasStore(defaults: defaults)
            favorites = FavoritesStore(defaults: defaults)
            ranking = LauncherRankingStore(fileURL: folder.url.appending(path: "ranking.json"))
            index = AppIndex(ranking: ranking, aliases: aliases)
            settings = AISettingsStore(
                defaults: defaults, isAppleIntelligenceAvailable: { available.get() })
            var isEnabled: () -> Bool = { true }
            presets = ChatPresetStore(directory: folder.url.appending(path: "presets")) { isEnabled() }
            isEnabled = { [unowned self] in self.isEnabled }
            coordinator = ChatPresetCoordinator(
                presets: presets, chats: chats, appIndex: index, aliases: aliases, favorites: favorites,
                ranking: ranking, settings: settings, isEnabled: { isEnabled() },
                show: { [unowned self] in shown.append($0) },
                report: { [unowned self] in reports.append($0) })
            presets.onChange = { [unowned self] _ in coordinator.applyPresence() }
            presets.load()
            coordinator.applyPresence()
            // Publishes the shipped rows; a new index is empty until its first slice arrives.
            index.setWindowCommandsVisible(true)
        }

        isolated deinit { history.close() }

        /// What Settings' own process holds: another store over the same preferences.
        func settingsAliases() -> AliasStore { AliasStore(defaults: preferences.defaults) }

        var file: URL { folder.url.appending(path: "presets/chat-presets.json") }
        var rows: [AppEntry] { index.apps.filter { $0.kind == .chatPreset } }

        func results(_ query: String) -> AppIndex.Results {
            index.orderedResults(
                query: query, visibility: visibility, favorites: favorites, hotKeys: hotKeys)
        }

        func found(_ query: String) -> [String] { results(query).entries.map(\.id) }

        @discardableResult
        func save(
            _ name: String, model: AIModelSelection? = nil, toolScope: ChatToolScope = ChatToolScope(),
            opensIn: ChatPreset.Surface? = nil
        ) throws -> ChatPreset {
            try presets.add(
                ChatPreset(
                    name: name, instructions: "Draw it as a comic.", model: model, toolScope: toolScope,
                    opensIn: opensIn))
        }

        func point(at preset: ChatPreset) {
            aliases.setAlias("comic", for: preset.entryID)
            favorites.toggle(AppEntry(preset))
            ranking.visit(itemKey: preset.entryID, query: "co")
        }

        private func references(to preset: ChatPreset) -> [Bool] {
            [
                aliases.alias(for: preset.entryID) != nil, favorites.keys.contains(preset.entryID),
                ranking.hasRanking(for: preset.entryID)
            ]
        }

        func isPointedAt(_ preset: ChatPreset) -> Bool { references(to: preset).contains(true) }
        func hasAll(of preset: ChatPreset) -> Bool { !references(to: preset).contains(false) }

        /// Neither surface opens nor changes its chat, and the reader is told which preset to fix.
        func expectRefusal(of preset: ChatPreset, sourceLocation: SourceLocation = #_sourceLocation) {
            let (window, quickAI) = (chats.window, chats.quickAI)
            window.draft = "abc"
            coordinator.startChat(presetID: preset.id)
            #expect(shown.isEmpty, sourceLocation: sourceLocation)
            #expect(chats.window === window, sourceLocation: sourceLocation)
            #expect(window.session.preset == nil, sourceLocation: sourceLocation)
            #expect(window.draft == "abc", sourceLocation: sourceLocation)
            #expect(chats.quickAI === quickAI, sourceLocation: sourceLocation)
            #expect(quickAI.session.preset == nil, sourceLocation: sourceLocation)
            #expect(reports.count == 1, sourceLocation: sourceLocation)
            #expect(reports.first?.contains(preset.name) == true, sourceLocation: sourceLocation)
        }
    }
}
