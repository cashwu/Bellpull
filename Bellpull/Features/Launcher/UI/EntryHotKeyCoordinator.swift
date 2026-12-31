import Foundation

/// Records a launcher row's global hotkey from its ⌘K menu.
@MainActor
final class EntryHotKeyCoordinator {
    /// `isAvailable` turns false once the item is gone, which ends the recording.
    typealias Record = (
        _ name: String, _ action: HotKeyAction, _ isAvailable: @escaping @MainActor () -> Bool
    ) async -> Void

    private let hotKeys: HotKeyManager
    private let appIndex: AppIndex
    private let record: Record
    private let warn: (_ message: String) -> Void

    init(
        hotKeys: HotKeyManager, appIndex: AppIndex, record: @escaping Record,
        warn: @escaping (_ message: String) -> Void
    ) {
        self.hotKeys = hotKeys
        self.appIndex = appIndex
        self.record = record
        self.warn = warn
    }

    /// The action's title, nil for a row no hotkey can run.
    func actionTitle(for entry: AppEntry) -> String? {
        guard let action = action(for: entry) else { return nil }
        return hotKeys.binding(for: action) == nil
            ? String(localized: "Add Hotkey…") : String(localized: "Edit Hotkey…")
    }

    /// Whether the hotkey changed.
    func editHotKey(of entry: AppEntry) async -> Bool {
        guard let action = action(for: entry) else { return false }
        let previous = hotKeys.binding(for: action)
        // A custom command waiting for arguments may be on screen without being in the index.
        let wasListed = isListed(entry)
        await record(entry.name, action) { [self] in
            self.action(for: entry) != nil && (!wasListed || isListed(entry))
        }
        let binding = hotKeys.binding(for: action)
        guard binding != previous else { return false }
        // Settings warns inside its field; a launcher row has nowhere to say the key is dead.
        if let binding, hotKeys.modifierTapMonitor.needsAccessibility(for: binding) {
            warn(String(localized: "Check “\(Permissions.appControlName)” for modifier-only shortcuts."))
        }
        return true
    }

    private func isListed(_ entry: AppEntry) -> Bool {
        appIndex.apps.contains { $0.preferenceKey == entry.preferenceKey }
    }

    /// Hidden rows keep theirs, unlike an alias: hiding never stops a hotkey.
    private func action(for entry: AppEntry) -> HotKeyAction? {
        guard let action = entry.hotKeyAction, hotKeys.allowsAction?(action) ?? true else { return nil }
        return action
    }
}
