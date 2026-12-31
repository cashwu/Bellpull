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
    private let hotKeys: HotKeyManager
    private let settings: AISettingsStore
    private let isEnabled: () -> Bool
    private let show: (_ surface: ChatPreset.Surface, _ keepsChat: Bool) -> Void
    private let closeIfInFront: (ChatPreset.Surface) -> Bool
    private let attach: ([URL], AIChatState) -> Void
    private let needsAnotherModel: (ChatPreset) -> Void
    private let report: (String) -> Void

    /// `show` closes the launcher or turns it into Quick AI, told whether the surface goes on with the
    /// chat it had; `needsAnotherModel` and `report` always close it.
    init(
        presets: ChatPresetStore, chats: AIChatSurfacesState, appIndex: AppIndex, aliases: AliasStore,
        favorites: FavoritesStore, ranking: LauncherRankingStore, hotKeys: HotKeyManager,
        settings: AISettingsStore, isEnabled: @escaping () -> Bool,
        show: @escaping (_ surface: ChatPreset.Surface, _ keepsChat: Bool) -> Void,
        closeIfInFront: @escaping (ChatPreset.Surface) -> Bool,
        attach: @escaping ([URL], AIChatState) -> Void,
        needsAnotherModel: @escaping (ChatPreset) -> Void, report: @escaping (String) -> Void
    ) {
        self.presets = presets
        self.chats = chats
        self.appIndex = appIndex
        self.aliases = aliases
        self.favorites = favorites
        self.ranking = ranking
        self.hotKeys = hotKeys
        self.settings = settings
        self.isEnabled = isEnabled
        self.show = show
        self.closeIfInFront = closeIfInFront
        self.attach = attach
        self.needsAnotherModel = needsAnotherModel
        self.report = report
    }

    /// Matches the launcher's rows, and the hotkeys, to the store and the AI switch.
    func applyPresence() {
        appIndex.setChatPresets(isEnabled() ? presets.presets : [])
        // Only a library that was read can say which presets are gone.
        guard isEnabled(), presets.isAvailable else { return }
        hotKeys.removeChatPresetBindings(keeping: Set(presets.presets.map(\.id)))
    }

    /// Settles a missing default model first, or opening the window would pick one after the check.
    func startChat(presetID: UUID) {
        guard isEnabled(), let preset = presets.preset(id: presetID) else { return }
        start(preset)
    }

    /// Finder's subtitle files, staged in a chat with the preset chosen for them and never sent.
    func startSubtitleChat(files: [URL]) {
        guard isEnabled() else {
            report(String(localized: "Bellpull AI is off"))
            return
        }
        if let preset = settings.subtitlePresetID.flatMap(presets.preset(id:)) {
            guard let chat = start(preset) else { return }
            attach(files, chat)
        } else {
            let keepsChat = chats.window.session.messages.isEmpty
            chats.newWindowChat()
            show(.window, keepsChat)
            attach(files, chats.window)
        }
    }

    /// The chat it opened, or nil when the preset needs another model first.
    @discardableResult
    private func start(_ preset: ChatPreset) -> AIChatState? {
        settings.resolveDefaultModel()
        // The on-device model is never sent instructions, so the preset would do nothing.
        guard settings.effectiveModel(for: preset.model)?.isOnDevice != true else {
            needsAnotherModel(preset)
            return nil
        }
        let surface = preset.opensIn ?? .window
        let keepsChat = chat(on: surface).session.messages.isEmpty
        switch surface {
        case .window: chats.startWindowChat(from: preset)
        case .quickAI: chats.startQuickAIChat(from: preset)
        }
        show(surface, keepsChat)
        return chat(on: surface)
    }

    /// The hotkey's press: over its own chat with nothing sent yet, it closes that again.
    func toggleChat(presetID: UUID) {
        guard isEnabled(), let preset = presets.preset(id: presetID) else { return }
        let surface = preset.opensIn ?? .window
        let session = chat(on: surface).session
        if session.preset?.presetID == presetID, session.messages.isEmpty, closeIfInFront(surface) { return }
        startChat(presetID: presetID)
    }

    private func chat(on surface: ChatPreset.Surface) -> AIChatState {
        switch surface {
        case .window: chats.window
        case .quickAI: chats.quickAI
        }
    }

    /// Chats it started keep their stamp; only the preset goes.
    func remove(id: UUID) {
        // Unwound only once the preset is gone, so a kept one never loses its alias. The store's change
        // has already taken the hotkey, in `applyPresence`.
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
