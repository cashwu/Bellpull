import Foundation

/// Window management's lists in the settings format. Shortcuts and aliases stay out of the records and
/// sync through their own sources.
@MainActor
struct WindowManagementSettingsFile {
    let sizes: CustomWindowSizeStore
    let layouts: WindowLayoutStore
    let rooms: RoomStore
    let aliases: AliasStore
    let hotKeys: HotKeyManager

    func customSizesBinding(for key: SettingsFileKey) -> SettingsFileBinding {
        SettingsFileBinding(
            key,
            read: { .array(sizes.sizes.map(WindowManagementFileFormat.json)) },
            write: { json in
                guard let decoded = WindowManagementFileFormat.customSizes(from: json) else {
                    return [.invalidValue(key)]
                }
                let previous = Set(sizes.sizes.map(\.entryID))
                let kept = sizes.replace(with: decoded.records)
                clearShortcuts(
                    ofRecordsBut: Dictionary(uniqueKeysWithValues: sizes.sizes.map { ($0.id, $0.entryID) }),
                    previous: previous, bound: hotKeys.boundCustomWindowSizeIDs, action: HotKeyAction.customWindowSize)
                return report(
                    decoded, kept: kept, key: key,
                    skippedMessage: {
                        String(localized: "\($0) custom sizes were skipped: a name is empty or used twice")
                    })
            })
    }

    func layoutsBinding(for key: SettingsFileKey) -> SettingsFileBinding {
        SettingsFileBinding(
            key,
            read: { .array(layouts.layouts.map(WindowManagementFileFormat.json)) },
            write: { json in
                guard let decoded = WindowManagementFileFormat.layouts(from: json) else {
                    return [.invalidValue(key)]
                }
                let previous = Set(layouts.layouts.map(\.entryID))
                let kept = layouts.replace(with: decoded.records)
                clearShortcuts(
                    ofRecordsBut: Dictionary(uniqueKeysWithValues: layouts.layouts.map { ($0.id, $0.entryID) }),
                    previous: previous, bound: hotKeys.boundWindowLayoutIDs, action: HotKeyAction.windowLayout)
                return report(
                    decoded, kept: kept, key: key,
                    skippedMessage: {
                        String(
                            localized: """
                                \($0) layouts were skipped: a name is empty or used twice, or it has no apps
                                """)
                    })
            })
    }

    func roomsBinding(for key: SettingsFileKey) -> SettingsFileBinding {
        SettingsFileBinding(
            key,
            read: { .array(rooms.rooms.map(WindowManagementFileFormat.json)) },
            write: { json in
                guard let decoded = WindowManagementFileFormat.rooms(from: json) else {
                    return [.invalidValue(key)]
                }
                let learned = Dictionary(
                    rooms.rooms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                let previous = Set(rooms.rooms.map(\.entryID))
                let kept = rooms.replace(
                    with: decoded.records.map { room in learned[room.id].map(room.keepingRuntime) ?? room })
                clearShortcuts(
                    ofRecordsBut: Dictionary(uniqueKeysWithValues: rooms.rooms.map { ($0.id, $0.entryID) }),
                    previous: previous, bound: hotKeys.boundWindowRoomIDs, action: HotKeyAction.windowRoom)
                return report(
                    decoded, kept: kept, key: key,
                    skippedMessage: {
                        String(
                            localized: """
                                \($0) rooms were skipped: a name is empty or used twice, or it has no windows
                                """)
                    })
            })
    }

    // MARK: - Records

    private func report<Value>(
        _ decoded: WindowManagementFileFormat.Decoded<Value>, kept: Int, key: SettingsFileKey,
        skippedMessage: (Int) -> String
    ) -> [SettingsFileIssue] {
        var issues = decoded.problems.map { SettingsFileIssue.invalidEntry(key, $0) }
        let skipped = decoded.records.count - kept
        if skipped > 0 {
            issues.append(.invalidEntry(key, skippedMessage(skipped)))
        }
        return issues
    }

    /// A record the list dropped takes its shortcut and alias with it. `live` has entry IDs by record.
    private func clearShortcuts(
        ofRecordsBut live: [UUID: String], previous: Set<String>, bound: [UUID],
        action: (UUID) -> HotKeyAction
    ) {
        for id in bound where live[id] == nil { hotKeys.setBinding(nil, for: action(id)) }
        aliases.removeKeys(previous.subtracting(live.values))
    }
}
