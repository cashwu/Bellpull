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

### Combined exchange-rate cache

| Field               | Details                                                                                                                                                                                                                                                                                                                                             |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Added               | 2026-12-23 [#2170](https://github.com/abue-ammar/tinycast/pull/2170)                                                                                                                                                                                                                                                                                |
| Purpose             | On the first cache read, accept an existing flat `currency-rates.json` in the bundle cache. Use its date for fiat and for crypto if it contains coin prices. The next download or failed attempt saves independent entries.                                                                                                                         |
| Safe to remove when | A release has written separate entries and users who skipped it can redownload rates on their next online conversion. Until then, keep the old table available offline.                                                                                                                                                                             |
| Remove              | In `Tinycast/Features/Calculator/CurrencyRateStore.swift`, remove the `combined` fallback in `read(_:)`. Remove `Snapshot.pricesCoins` from `Packages/CalculatorEngine/Sources/CalculatorEngine/Currency/CurrencyFeed.swift` and `existingDownloadsKeepWorkingOffline` from `Tests/TinycastTests/Features/Calculator/CurrencyRateStoreTests.swift`. |
| Keep                | The per-feed cache, file path, retry times and rate conversion tests.                                                                                                                                                                                                                                                                               |
| Verify              | Search for `pricesCoins` and `existingDownloadsKeepWorkingOffline`. Run `CurrencyRateStoreTests` and `CurrencyTests` with the normal full checks.                                                                                                                                                                                                   |

### Native extension leftovers

| Field | Details |
| --- | --- |
| Added | 2026-12-31, with the removal of native extensions. |
| Purpose | Native extensions wrote `extension-command:<id>/<command>` IDs into the widget layout and the favorites. `WidgetLayout` drops such a card whenever it reads a saved layout, a backup or a synced folder, and shares its room among the others. Without this the whole layout is refused. `ListFolderSyncSource` keeps such a favorite on this Mac without publishing it. The saved copy changes only when the layout is next saved. With folder sync on, the first sync after the update publishes the reduced layout as this Mac's edit, dated like any change found at launch, so it can replace an older edit from another Mac. Old aliases, hidden marks, ranking records and allowed links with these IDs do nothing and also stay. Old shortcuts, preferences, `extensions.json` and Keychain items stay where they are, unread. |
| Safe to remove when | Every Mac, backup and synced folder in use has saved its widget layout once without such a card, and no Mac's `favoriteApps` still holds an `extension-command:` key. Nothing clears those keys, so strip them first: without the prefix check they would be published to other Macs. After that, an old backup that still has one loses its layout on import. |
| Remove | `Tinycast/Features/Launcher/Model/RetiredEntry.swift`, its use in `ListFolderSyncSource.isLocalOnly` and in `WidgetLayout.restore(_:)`. `restore(_:)` and `init(from:)` can then go back to synthesized decoding. Remove the tests listed under Verify, and the note in `docs/features/settings-file.md`. |
| Keep | Any other unknown card still refuses the whole layout. Apple Shortcuts and snippets stay local-only favorites. |
| Verify | Search for `RetiredEntry` and `extension-command:`. Run `WidgetTests`, `SettingsBackupTests`, `HotKeyDispatchTests`, `DeepLinkTests` and `FolderSyncShortcutTests`. |

## Removed migrations

| Migration                       | Added                     | Removed                                                              |
| ------------------------------- | ------------------------- | -------------------------------------------------------------------- |
| Developer extension preferences | 2026-12-19 `7a4d6d198455` | 2026-12-21 [#2160](https://github.com/abue-ammar/tinycast/pull/2160) |
| Legacy extension removal        | 2026-12-19 `7a4d6d198455` | 2026-12-21 [#2160](https://github.com/abue-ammar/tinycast/pull/2160) |
