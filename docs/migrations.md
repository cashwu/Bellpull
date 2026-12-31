# Migrations

Give each temporary migration one entry under **Active migrations**. Add it with the code and
update it whenever the implementation changes. Someone removing it should be able to work from
the entry alone.

| Field               | What to record                                                                                                                                        |
| ------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| Added               | Date (`YYYY-MM-DD`) and the commit that introduced the migration.                                                                                     |
| Purpose             | Which old state it repairs, when it runs and which files, keys or records it touches.                                                                 |
| Safe to remove when | What makes the migration unnecessary, including what happens if someone skips the update.                                                             |
| Remove              | Exact paths and symbols for the implementation, every call site and any helpers, flags, tests, fixtures, strings or docs used only by this migration. |
| Keep                | Shared code, data and behavior that must survive removal.                                                                                             |
| Verify              | Search terms and tests that prove the cleanup is complete and the retained behavior still works.                                                      |

When removing a migration, work through its checklist. Search the repository for the listed symbols
and keys, inspect every remaining match and run the [affected checks](testing.md#definition-of-done).
Replace the active entry with a single history row below.

## Active migrations

### Exchange-rate cache from the previous source

| Field | Details |
| --- | --- |
| Added | 2026-12-31, with the change of rate source. |
| Purpose | An older `currency-rates.json` in the bundle cache holds either one flat table or separate `fiat` and `crypto` entries. `CurrencyRateStore` reads both as one table without a download time, so the first conversion downloads a new one. The old rates and their oldest date only answer when both hosts fail. That date is the old download time shown as a UTC day, so it can be a day off the local one. The next download or failed attempt saves the new format. |
| Safe to remove when | Every Mac in use has converted a currency once since the update. A Mac that hasn't only needs to be online for its next conversion. |
| Remove | `OldFile` and its use in `read(_:)` in `Bellpull/Features/Calculator/CurrencyRateStore.swift`. `CurrencyRates.init(perDollar:date:)` can then be internal. Remove `anOldFileIsReplacedByTheFirstDownload`, `anOldFileAnswersWithItsDateWhileBothHostsFail` and `oldFiles` from `CurrencyRateStoreTests`. |
| Keep | The file path, the current format, the retry time and `anUnreadableFileStartsOver`. |
| Verify | Search for `OldFile` and `oldFiles`. Run `CurrencyRateStoreTests`. |

### Flight Tracker leftovers

| Field | Details |
| --- | --- |
| Added | 2026-12-31, with the removal of the Flight Tracker widget. |
| Purpose | An older version could save a `flightTracker` card in the widget layout. `WidgetLayout` drops it whenever it reads a saved layout, a backup or a synced folder, and shares its room among the others. Without this a saved or synced layout is refused whole, clock zones included, and a backup loses its whole Settings & Shortcuts part. Saving and folder sync then behave as described under [native extension leftovers](#native-extension-leftovers). The old `widgetFlight` preference stays where it is, unread, and an `appearance.widgetFlight` item in a synced folder is kept there without being applied. |
| Safe to remove when | Every Mac, backup and synced folder in use has saved its widget layout once without the card. After that, importing an old backup that still has one skips everything in its Settings & Shortcuts part, such as preferences, shortcuts, favorites and aliases. |
| Remove | The `flightTracker` check in `WidgetLayout.isRetired(_:)`, and the note in `docs/features/settings-file.md`. Remove `aLayoutWithTheRemovedFlightCardKeepsEveryOtherCard`, `aPreferenceWithTheRemovedFlightCardOpensAndCanBeEdited`, `theRemovedFlightWidgetLeavesTheOtherCards`, and the flight argument of `aBackupWithARemovedCardRestoresItsOtherCards`. |
| Keep | `restore(_:)` and `isRetired(_:)` while the native extension entry is active. Any other unknown card still refuses the whole layout. |
| Verify | Search for `flightTracker` and `widgetFlight`. Run `WidgetTests`, `SettingsBackupTests`, `SettingsFileTests` and `FolderSyncSettingsTests`. |

### iCloud Sync leftovers

| Field | Details |
| --- | --- |
| Added | 2026-12-31, with the removal of iCloud Sync. |
| Purpose | At each launch the main app removes three preferences (`iCloudSyncEnabled`, `iCloudSyncDisabledCategories`, `iCloudSyncOptedInCategories`) and the `CloudSync` folder in the bundle's Application Support folder, which held the sync state. Nothing reads them, so a Mac that skips this only keeps unused data. `launcherWaitingRecords`, the shortcuts and aliases waiting for a missing app, is not removed: it stays unread. |
| Safe to remove when | Every Mac in use has launched a version with this once. |
| Remove | `Bellpull/App/CloudSyncLeftovers.swift`, its call in `AppCore.start(launchedByUser:)`, and `Tests/BellpullTests/App/CloudSyncLeftoversTests.swift`. |
| Keep | The `FolderSync` folder beside it, and `SyncSource`, `RecordSyncSource` and `SyncEntryKey` in `Features/FolderSync/`, which folder sync uses. |
| Verify | Search for `CloudSync`. Run `AppSuite` and `FolderSyncSuite`. |

### Native extension leftovers

| Field | Details |
| --- | --- |
| Added | 2026-12-31, with the removal of native extensions. |
| Purpose | Native extensions wrote `extension-command:<id>/<command>` IDs into the widget layout and the favorites. `WidgetLayout` drops such a card whenever it reads a saved layout, a backup or a synced folder, and shares its room among the others. Without this a saved or synced layout is refused whole, and a backup loses its whole Settings & Shortcuts part. `ListFolderSyncSource` keeps such a favorite on this Mac without publishing it. The saved copy changes only when the layout is next saved. With folder sync on, the first sync after the update publishes the reduced layout as this Mac's edit, dated like any change found at launch, so it can replace an older edit from another Mac. Old aliases, hidden marks, ranking records and allowed links with these IDs do nothing and also stay. Old shortcuts, preferences, `extensions.json` and Keychain items stay where they are, unread. |
| Safe to remove when | Every Mac, backup and synced folder in use has saved its widget layout once without such a card, and no Mac's `favoriteApps` still holds an `extension-command:` key. Nothing clears those keys, so strip them first: without the prefix check they would be published to other Macs. After that, importing an old backup that still has one skips everything in its Settings & Shortcuts part, such as preferences, shortcuts, favorites and aliases. |
| Remove | `Bellpull/Features/Launcher/Model/RetiredEntry.swift`, its use in `ListFolderSyncSource.isLocalOnly` and in `WidgetLayout.isRetired(_:)`. Once the [Flight Tracker entry](#flight-tracker-leftovers) is gone too, `isRetired(_:)`, `restore(_:)` and `init(from:)` can go back to synthesized decoding. Remove the tests listed under Verify, and the note in `docs/features/settings-file.md`. |
| Keep | Any other unknown card still refuses the whole layout. Apple Shortcuts and snippets stay local-only favorites. |
| Verify | Search for `RetiredEntry` and `extension-command:`. Run `WidgetTests`, `SettingsBackupTests`, `HotKeyDispatchTests`, `DeepLinkTests` and `FolderSyncShortcutTests`. |

### Turn files from before the rename

| Field | Details |
| --- | --- |
| Added | 2026-12-31, with the rename of the code to Bellpull. |
| Purpose | A crash during an AI turn leaves `tinycast-mcp-*.json` or `tinycast-prompt-*.txt` in `InstalledAI/Workspace` when an older version was running. The first can hold an MCP server's secrets. `InstalledAIManager` deletes both at launch, like the `bellpull-` files that replaced them. |
| Safe to remove when | Every Mac in use has launched a version with this once. |
| Remove | The `tinycast-` prefix in `InstalledAIManager.removeStaleTurnFiles(in:olderThan:)`, and the `tinycast-` names in `aLaunchDeletesTheTurnFilesACrashLeft`. |
| Keep | The cleanup of `bellpull-mcp-*` and `bellpull-prompt-*`. |
| Verify | Search for `tinycast-mcp` and `tinycast-prompt`. Run `AIProviderTests`. |

### Data from Tinycast's bundle identifier

| Field | Details |
| --- | --- |
| Added | 2027-01-01, with the change of bundle identifier. |
| Purpose | Before anything else at launch, the main app copies `~/Library/Application Support/com.abueammar.tinycast` and the preferences of that domain to `com.cash.bellpull`, and points saved paths at the new folder. The Debug build does the same from `com.abueammar.tinycast.dev`. It runs while the new folder is missing or empty and the `tinycastMigrationDone` preference is not set. The old data is never changed. |
| Safe to remove when | Every Mac in use has launched a version with this once. A Mac that skips it starts empty; its old data stays where it was. |
| Remove | `Bellpull/App/TinycastMigration.swift`, `Bellpull/App/TinycastMigrationSession.swift`, the call in `BellpullLaunch.main()`, `Tests/BellpullTests/App/TinycastMigrationTests.swift`, the strings only these use, and the notes in `docs/architecture.md`, `docs/tdd.md` and `docs/testing.md`. |
| Keep | `UTType.tinycastBackup` and its Info.plist entry, which import old backups, and the old names listed in the [design](superpowers/specs/2027-01-01-bundle-id.md) (R9). |
| Verify | Search for `TinycastMigration`. Run `AppSuite`. |

## Removed migrations

| Migration                       | Added                     | Removed                                                              |
| ------------------------------- | ------------------------- | -------------------------------------------------------------------- |
| Developer extension preferences | 2026-12-19 `7a4d6d198455` | 2026-12-21 [#2160](https://github.com/abue-ammar/tinycast/pull/2160) |
| Legacy extension removal        | 2026-12-19 `7a4d6d198455` | 2026-12-21 [#2160](https://github.com/abue-ammar/tinycast/pull/2160) |
