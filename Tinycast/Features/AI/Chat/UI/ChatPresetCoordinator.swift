import Foundation

/// Presets as launcher rows: their presence, starting a chat from one, and deletion.
@MainActor
final class ChatPresetCoordinator {
    private let presets: ChatPresetStore
    private let chats: AIChatSurfacesState
    private let appIndex: AppIndex
    private let aliases: AliasStore
    private let favorites: FavoritesStore
    private let ranking: LauncherRankingStore
    private let settings: AISettingsStore
    private let isEnabled: () -> Bool
    private let show: () -> Void
    private let report: (String) -> Void

    /// `show` and `report` both close the launcher.
    init(
        presets: ChatPresetStore, chats: AIChatSurfacesState, appIndex: AppIndex, aliases: AliasStore,
        favorites: FavoritesStore, ranking: LauncherRankingStore, settings: AISettingsStore,
        isEnabled: @escaping () -> Bool, show: @escaping () -> Void, report: @escaping (String) -> Void
    ) {
        self.presets = presets
        self.chats = chats
        self.appIndex = appIndex
        self.aliases = aliases
        self.favorites = favorites
        self.ranking = ranking
        self.settings = settings
        self.isEnabled = isEnabled
        self.show = show
        self.report = report
    }

    /// Matches the launcher's rows to the store and the AI switch.
    func applyPresence() {
        appIndex.setChatPresets(isEnabled() ? presets.presets : [])
    }

    /// Settles a missing default model first, or opening the window would pick one after the check.
    func startChat(presetID: UUID) {
        guard isEnabled(), let preset = presets.preset(id: presetID) else { return }
        settings.resolveDefaultModel()
        // The on-device model is never sent instructions, so the preset would do nothing.
        guard settings.effectiveModel(for: preset.model)?.isOnDevice != true else {
            report(String(localized: "Use a model other than Apple Intelligence for “\(preset.name)”"))
            return
        }
        chats.startWindowChat(from: preset)
        show()
    }

    /// Chats it started keep their stamp; only the preset goes.
    func remove(id: UUID) {
        // Unwound only once the preset is gone, so a kept one never loses its alias.
        do {
            guard let removed = try presets.remove(id: id) else { return }
            chats.followPreset(id: id, to: nil)
            aliases.removeKeys([removed.entryID])
            favorites.remove(keys: [removed.entryID])
            ranking.reset(itemKey: removed.entryID)
        } catch {
            report(error.localizedDescription)
        }
    }
}
