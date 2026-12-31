import Testing

@testable import Tinycast

extension SettingsSuite {
    /// This fork gives chat presets a pane of their own, where upstream keeps them in the AI pane.
    @MainActor
    @Suite("Chat Presets pane")
    struct SettingsChatPresetsTests {
        @Test func theSidebarListsThePaneBetweenAIAndQuickActions() throws {
            let tabs = SettingsSection.features.tabs
            let ai = try #require(tabs.firstIndex(of: .ai))
            #expect(Array(tabs[ai...].prefix(3)) == [.ai, .chatPresets, .quickActions])
        }

        @Test func aDeepLinkSlugOpensThePane() {
            #expect(SettingsTab(slug: "chat-presets") == .chatPresets)
        }

        /// E21: AI Chat's "Add Chat Preset…" and "Manage Presets…" both ask for this.
        @Test func managingPresetsFromAIChatOpensThePane() {
            #expect(AIChatCoordinator.presetSettings.tab == .chatPresets)
        }

        @Test func searchingForPresetsFindsThePaneFirst() throws {
            let first = try #require(SettingsSearchCatalog.results(for: "chat presets").first)
            #expect(first.tab == .chatPresets)
            #expect(first.target == nil)
        }

        @Test func addingAPresetIsFoundOnThePane() throws {
            let entries = SettingsSearchCatalog.entries.filter { $0.title == "Add Chat Preset" }
            #expect(entries.map(\.tab) == [.chatPresets])
        }

        @Test(arguments: ["alias", "quick ai"])
        func whatAPresetsRowAndEditorOfferIsFoundOnThePane(_ query: String) {
            let found = SettingsSearchCatalog.results(for: query).filter { $0.tab == .chatPresets }
            #expect(found.map(\.title).contains("Add Chat Preset"))
        }

        /// E21: the AI pane no longer has the section, so no result may lead there for it.
        @Test func theAIPaneOffersNothingAboutPresets() {
            let titles = SettingsSearchCatalog.entries.filter { $0.tab == .ai }.map(\.title)
            #expect(!titles.isEmpty)
            #expect(!titles.contains { $0.localizedCaseInsensitiveContains("preset") })
        }
    }
}
