import AppKit
import SystemConfiguration

extension AppCore {
    func makeFolderSyncCoordinator() -> FolderSyncCoordinator {
        FolderSyncCoordinator(
            settings: settings, hotKeys: hotKeys, makeSources: { [unowned self] in makeFolderSyncSources() },
            openStore: { await FolderSyncStateStore.open() },
            deviceName: SCDynamicStoreCopyComputerName(nil, nil) as String?
                ?? ProcessInfo.processInfo.hostName,
            showMessage: { [unowned self] in showMessage($0, tone: .neutral) })
    }

    private func makeFolderSyncSources() -> FolderSyncCoordinator.Sources {
        let owners = FolderSyncOwners(
            quicklinks: quicklinks, quickActions: customQuickActions, chatPresets: chatPresets,
            settingsItems: .init(
                layouts: windowLayouts, rooms: rooms, sizes: customWindowSizes, appIndex: appIndex))
        let lists = LauncherListSyncSource(
            favorites: favorites, fallbacks: fallbacks,
            entryKeys: { [unowned self] in
                SyncEntryKey(
                    snippetFolder: snippetsStore.snippetsDirectory,
                    homeDirectory: FileManager.default.homeDirectoryForCurrentUser)
            })
        let shortcuts = HotKeySyncSource(hotKeys: hotKeys, owners: owners)
        let sources: [any FolderSyncSource] = [
            RecordFolderSyncSource.quicklinks(quicklinks, aliases: aliases, hotKeys: hotKeys),
            RecordFolderSyncSource.chatPresets(
                chatPresets, aliases: aliases, hotKeys: hotKeys,
                isActive: { [unowned self] in settings.aiEnabled }),
            RecordFolderSyncSource.quickActions(customQuickActions, aliases: aliases, hotKeys: hotKeys),
            ListFolderSyncSource.favorites(lists), ListFolderSyncSource.fallbacks(lists),
            SettingsFolderSyncSource(
                bindings: SettingsFileSchema.bindings(
                    settings: settings, ai: aiSettings, quickActions: quickActionSettings,
                    visibility: visibility,
                    windowManagement: WindowManagementSettingsFile(
                        sizes: customWindowSizes, layouts: windowLayouts, rooms: rooms, aliases: aliases,
                        hotKeys: hotKeys))),
            AliasSyncSource(aliases: aliases, owners: owners),
            HiddenItemsSyncSource(visibility: visibility, owners: owners), shortcuts
        ]
        return (sources, shortcuts)
    }
}

extension FolderSyncOwners.SettingsItems {
    @MainActor
    init(layouts: WindowLayoutStore, rooms: RoomStore, sizes: CustomWindowSizeStore, appIndex: AppIndex) {
        self.init(
            layouts: layouts, rooms: rooms, sizes: sizes,
            // Every scanned entry: one whose launcher category is off is still on this Mac.
            installedEntries: { [appIndex] in appIndex.apps },
            locateApps: { NSWorkspace.shared.urlsForApplications(withBundleIdentifier: $0) })
    }
}
