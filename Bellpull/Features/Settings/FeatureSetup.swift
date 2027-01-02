import Foundation

/// An imported item can suggest setup, but it can never authorize a feature.
enum SetupFeature: Hashable, Codable, Sendable {
    case pane(SettingsTab)
    case customCommands
    case hyperKey
    case imageModification
    case safari
    case speedtest
    case modifierShortcuts

    static func owner(of action: HotKeyAction) -> Self? {
        switch action {
        case .command(let command):
            if command.owner == .commands { return .customCommands }
            return .pane(command.owner ?? .commands)
        case .windowCommand, .windowLayout, .windowRoom, .customWindowSize:
            return .pane(.windowManagement)
        case .customCommand: return .customCommands
        case .app: return .pane(.applications)
        case .settingsPane: return .pane(.systemSettings)
        case .systemAction: return .pane(.systemActions)
        case .quicklink: return .pane(.quicklinks)
        case .quickAction: return .pane(.quickActions)
        case .chatPreset: return .pane(.ai)
        case .appleShortcut: return .pane(.appleShortcuts)
        case .snippet: return .pane(.snippets)
        case .raycastCommand(let id):
            if RaycastExtensionCommandRef(entryID: id)?.extensionName == "sips" { return .imageModification }
            if RaycastExtensionCommandRef(entryID: id)?.extensionName == "safari" { return .safari }
            if RaycastExtensionCommandRef(entryID: id)?.extensionName == "speedtest" { return .speedtest }
            return .pane(RaycastExtensionCommandRef(entryID: id)?.extensionName == "uuid-generator"
                ? .nativeExtensions : .raycastExtensions)
        case .dictation: return .pane(.dictation)
        case .togglePalette: return nil
        }
    }

    @MainActor
    func needsSetup(
        settings: AppSettings, visibility: VisibilityStore, uuidApproved: Bool = false,
        speedtestApproved: Bool = false, safariApproved: Bool = false, imageApproved: Bool = false
    ) -> Bool {
        switch self {
        case .customCommands: !settings.customCommandsEnabled
        case .hyperKey: settings.hyperKey == .none
        case .imageModification: !imageApproved
        case .safari: !safariApproved
        case .speedtest: !speedtestApproved
        case .modifierShortcuts: false
        case .pane(.applications): !visibility.isKindEnabled(.application)
        case .pane(.systemSettings): !visibility.isKindEnabled(.systemSettings)
        case .pane(.systemActions): !visibility.isKindEnabled(.systemAction)
        case .pane(.commands): !visibility.isKindEnabled(.command)
        case .pane(.notes): !settings.notesEnabled
        case .pane(.snippets): !settings.snippetsEnabled
        case .pane(.quicklinks): !settings.quicklinksEnabled
        case .pane(.fileSearch): !settings.fileSearchEnabled
        case .pane(.screenshots): !settings.screenshotsEnabled
        case .pane(.windowManagement): !settings.windowManagementEnabled
        case .pane(.clipboard): !settings.clipboardEnabled
        case .pane(.emoji): !settings.emojiEnabled
        case .pane(.nativeExtensions): !uuidApproved
        case .pane(.raycastExtensions): !settings.raycastExtensionsEnabled
        case .pane(.navigation): !settings.navigationEnabled
        case .pane(.calendar): !settings.calendarEnabled
        case .pane(.ai): !settings.aiEnabled
        case .pane(.quickActions): !settings.quickActionsEnabled
        case .pane(.dictation): !settings.dictationEnabled
        case .pane(.appleShortcuts): !settings.appleShortcutsEnabled
        case .pane: false
        }
    }

    @MainActor
    func needsReview(
        settings: AppSettings, visibility: VisibilityStore, hasAppControl: Bool,
        fileIndex: FileIndexer.Status, hyperKey: HyperKeyManager.Status, modifierTapsNeedAccessibility: Bool,
        uuidApproved: Bool = false, speedtestApproved: Bool = false, safariApproved: Bool = false, imageApproved: Bool = false
    ) -> Bool {
        if needsSetup(
            settings: settings, visibility: visibility, uuidApproved: uuidApproved,
            speedtestApproved: speedtestApproved, safariApproved: safariApproved, imageApproved: imageApproved
        ) { return true }
        switch self {
        case .pane(.fileSearch): return fileIndex == .needsAccess || !settings.fileSearchShowInLauncher
        case .pane(.windowManagement), .pane(.snippets): return !hasAppControl
        case .hyperKey: return hyperKey != .active
        case .modifierShortcuts: return modifierTapsNeedAccessibility
        default: return false
        }
    }

    var title: String {
        switch self {
        case .imageModification: String(localized: "Image Modification")
        case .safari: "Safari"
        case .speedtest: "Speedtest"
        case .pane(let tab): tab.title
        case .hyperKey: SettingsAnchor.generalHyperKey.title
        case .modifierShortcuts: String(localized: "Modifier-only shortcuts")
        case .customCommands: SettingsAnchor.commandsCustomCommands.title
        }
    }

    var destination: (SettingsTab, SettingsTarget?) {
        switch self {
        case .imageModification, .safari, .speedtest: (.nativeExtensions, nil)
        case .pane(let tab): (tab, nil)
        case .hyperKey: (.general, .section(.generalHyperKey))
        case .modifierShortcuts: (.permissions, .section(.permissionsAccessibility))
        case .customCommands: (.commands, .section(.commandsCustomCommands))
        }
    }
}
