# Settings format

How preferences, the launcher's items and all of window management are written as JSON, one
`SettingsFileKey` per setting. Folder sync publishes one item per key in this format
([design](../superpowers/specs/2026-12-26-folder-sync-settings.md)), and [iCloud Sync](icloud-sync.md)
uses the same bindings. Hotkeys, aliases and hidden items also have a spelling here, but folder sync
carries them through sources of their own. The machinery lives in `Features/Settings/` (`Model/`,
`SettingsFileSchema.swift`), the launcher's part in `Features/Launcher/`, and window management's in
`Features/WindowManagement/`.

Nothing reads or writes `~/.config/tinycast/settings.json` any more. A file an earlier version left
there stays as it is.

## Invariants

- **`UserDefaults` owns the settings.** A binding reads and writes the same properties as the app.
- **A capability grant never has a key.** Snippets, Calendar access, Auto Join, Camera Preview,
  Quick Actions, extensions, MCP and clipboard text recognition can only be enabled in the app.
  `SettingsFileTests` checks those paths stay absent.
- **`SettingsFileSchema`'s switch is exhaustive.** A new `SettingsFileKey` case fails to build until it
  is bound to a property.
- **A bad value never costs a setting.** A key left out keeps its value; a value Tinycast can't use
  keeps the current one and is logged; an unknown key is ignored; invalid JSON applies nothing. An
  invalid record in a list is skipped and logged, and the rest still apply. A record's field left out
  or of the wrong type keeps its value, and `null` clears it.
- **Content and machine state never enter it.** Notes, snippets, custom commands, quicklinks, MCP
  servers and AI connections stay where they are, as do the folders notes and snippets
  live in, the palette's position, the shortcuts and aliases of content and Apple Shortcuts, and what a
  room learns by being entered.

## Layout

`appearance.showWidgetsInCompactMode` defaults to `false`. Set it to `true` to show the
configured row below Search in Compact mode. The shortcut list stays saved.

`appearance.widgets` holds the [launcher widget row](widgets.md). The example places Agenda
between Weather and World Clocks. A valid object includes all four fields. Cards have unique
identifiers and widths in twelfths. Use an empty array to clear the row or set `hidden` to keep
the placement. One to twelve distinct time zone identifiers are required. Choose the weather
city locally in Settings.

```json
{
  "cards": [
    { "id": "weather", "span": 3 },
    { "id": "agenda", "span": 6 },
    { "id": "worldClocks", "span": 3 }
  ],
  "hidden": false,
  "hideTitles": false,
  "zones": ["Europe/London", "Asia/Tokyo", "America/New_York"]
}
```

The other identifiers are `flightTracker`, `notes`, `aiUsage`, `chatSessions`, `nowPlaying`, `network`, `memory` and
`cpu`. Tinycast Dev also accepts `extension-command:<extension-id>/<command-name>` for a view
command that offers a widget. For example, use `extension-command:hello/browse-tasks` for
[Hello’s sample list](widgets.md#extension-lists-in-tinycast-dev). The layout cannot enable
Extensions. Invalid or incomplete arrangements leave the existing layout intact.

`appearance.widgetFlight` holds a flight number such as `"BA282"`. Use `null` to clear it.
The number stays out of backups and iCloud Sync. Only a visible Flight Tracker requests data.

`appearance.compactBarCommands` is an ordered array of zero to four unique command identifiers.
For example, `["command:clipboard-history", "command:search-emoji", "command:ai-chat"]` shows
Clipboard History, Emoji & Symbols and Quick AI in that order. Only the eight commands offered by
Compact Shortcuts are accepted; unknown, duplicate, unsupported or excess entries reject the whole
value. `[]` removes every shortcut, and omitting the key leaves the current selection unchanged.

| File                                                          | Role                                                                        |
| ------------------------------------------------------------- | --------------------------------------------------------------------------- |
| `Settings/Model/SettingsFileKey.swift`                        | Every key, in pane order; the raw value is its `section.name` path          |
| `Settings/Model/SettingsFileJSON.swift`                       | An ordered JSON tree, so records print in a readable key order              |
| `Settings/Model/SettingsFileValue.swift`                      | Value conversions; `SettingsFileRawValue` and `SettingsFileToken` for enums |
| `Settings/Model/SettingsFileBinding.swift`                    | One key bound to wherever its value lives                                   |
| `Settings/Model/SettingsFileFormat.swift`                     | The printer and the parser                                                  |
| `Settings/Model/SettingsFileIssue.swift`                      | Every problem a value can have, and the log's line for them                 |
| `Settings/Model/SettingsFileIdentity.swift`                   | A stable UUID from a string, for records written without an `id`            |
| `Settings/SettingsFileSchema.swift`                           | Each key's binding, and the enum conformances                               |
| `HotKeys/Model/HotKeySpelling.swift`                          | A binding as typed text                                                     |
| `HotKeys/Service/HotKeySettingsFile.swift`                    | Applies chords through `HotKeyManager`, conflicts reported                  |
| `Launcher/Model/LauncherFileFormat.swift`                     | A launcher item's shortcut, alias and visibility as JSON                    |
| `Launcher/Service/LauncherSettingsFile.swift`                 | Apps, panes, system actions and built-in commands                           |
| `WindowManagement/Model/WindowManagementFileFormat.swift`     | Command shortcuts and aliases, custom sizes, layouts and rooms as JSON      |
| `WindowManagement/Service/WindowManagementSettingsFile.swift` | Their five bindings, shortcuts and aliases included                         |

## Bindings

`AppCore.settingsBindings` builds the bindings once, and both syncs share their `read` and `write`. An
app or pane record waiting for its app to be installed is kept in `launcherWaitingRecords` and applies
after the scan that finds the app. Choosing a synced folder discards what waits, so an older record
never replaces what the folder has.

A side effect of a setting runs from an `AppCore` `track` sink, never from a pane's `.onChange`: a sync
can change a setting while no pane is open. Clipboard retention and AI retention are the two that
moved for this.

## The format

Sections follow the Settings sidebar and keys the rows of each pane. The app writes strict JSON with two
spaces of indent, every list item on its own line and a trailing newline, so equal values are equal bytes.
The example shows several keys at once; folder sync writes one per item.

```json
{
  "general": {
    "language": "en",
    "showInMenuBar": true,
    "popToRootSeconds": 0,
    "escapeKeyBehavior": "navigateBackOrClose",
    "autoSwitchInputSource": null
  },
  "clipboard": {
    "enabled": true,
    "retentionDays": 90,
    "defaultAction": "paste",
    "disabledApps": ["com.apple.keychainaccess", "com.apple.Passwords"]
  }
}
```

An enum is its raw value, an unset optional is `null`, and a number with a unit names it in the key.
Where a number has a special case, the case is a word:

| Key                                     | Values                                                                      |
| --------------------------------------- | --------------------------------------------------------------------------- |
| `general.language`                      | `"en"`, `"zh-Hant"`                                                         |
| `clipboard.retentionDays`               | 1, 7, 30, 90, 180, 365, `"forever"`                                         |
| `ai.retentionDays`                      | 7, 30, 90, `"forever"`                                                      |
| `ai.newChatAfterMinutes`                | 2, 5, 10, 30, `"never"`                                                     |
| `ai.toolRounds`                         | 10, 25, 50, 100, `"unlimited"`                                              |
| `ai.opensTo`                            | `"recent"`, `"newConversation"`                                             |
| `calendar.launcherLimit`                | 1, 3, 5, `"all"`                                                            |
| `calendar.span`                         | `"today"`, `"todayAndTomorrow"`, `"nextSevenDays"`                          |
| `calendar.menuBar`                      | `"disabled"`, `"meetingIcon"`, `"meetingTitle"`                             |
| `calendar.menuBarUpcomingEvents`        | `"today"`, or 2, 5, 10, 30 minutes before                                   |
| `calendar.hideCurrentEventAfterMinutes` | `"never"`, 0 (as it starts), 5, 10, 30                                      |
| `windowManagement.gap`                  | 0 to 64                                                                     |

On first launch, `general.language` is set to the primary system language if supported, otherwise
`"en"`. That explicit choice is saved; later system-language changes do not change it.

## Shortcut chords

`[fn+][ctrl+][option+][shift+][cmd+]key`, written in that order and read in any; `control`, `opt`,
`alt` and `command` also read. While a Hyper key is set, its chord is written `hyper+key`, as the app
shows ✦. The key is the lowercase character this Mac's keyboard types, or a name: `space`, `return`,
`enter`, `tab`, `delete`, `forward-delete`, `escape`, `left`, `right`, `up`, `down`, `home`, `end`,
`page-up`, `page-down`, `help`, `f1`–`f20`, `keypad-0`…; any other key is `key-<code>`. `cmd++` is the
plus key. Keyless bindings are `left|right ctrl|option|shift|cmd`, their `double-tap` forms,
`double-tap ctrl|option|shift|cmd`, `globe` and `double-tap globe`. The
recorder's rule holds: a chord needs ⌘, ⌥, ⌃ or fn unless its key is an F-key.

Every key clears the bindings it changes before any is set, and `HotKeySettingsFile.commit` sets them
once all keys have applied, so a chord that moves, even between sections, never collides with
where it was. A chord another action still holds is logged, and the old binding stays.

## Launcher items

Each pane that lists items writes the ones with something set, as records keyed by ID:
`applications.apps` and `systemSettings.panes` by bundle ID, `systemActions.actions` by action ID, and
built-in commands under the pane that lists them (`clipboard.commands`, `emoji.commands`, and the rest
in `commands.builtIn`) by their ID after `command:`. App Launcher and Dictation are
`general.launcherShortcut` and `dictation.shortcut`.

```json
"clipboard-history": { "shortcut": "cmd+shift+v", "alias": "ch", "showInLauncher": true }
```

- **A record left out has no shortcut, no alias, and is shown.**
- **An invalid launcher record keeps its current values** and is logged; it is never a deletion.
- **An app or pane Settings doesn't list waits**: not installed here, or outside the search scopes.
  Its record is not applied, is written back as read so another Mac's apps are never dropped, and
  applies after the scan that finds it.
- Partial edits to a waiting record keep its other fields. An applied record is still written
  after its last shortcut is cleared, even outside the search scopes.
- `applications.enabled`, `systemSettings.enabled`, `systemActions.enabled` and
  `commands.builtInEnabled` are each pane's category switch; `commands.enabled` stays custom commands'.

## Window management

- **`shortcuts`** lists all 39 commands by ID, `null` when unbound; one left out is unbound too.
- **`aliases`** lists only the commands that have one.
- **`customSizes`, `layouts` and `rooms`** each carry their record's `shortcut` and `alias`. A record
  keeps its `id`, because favorites, aliases, ranking and visibility key on it; one written without an
  `id` gets a stable one derived from its name.
- A custom size's `width` and `height` accept percentages such as `"33.3333%"` or points such as
  `"900pt"`. A bare number means points. A layout app's `width` and `height` are fractions of its
  display, in full precision.
- A room's window numbers and when it was last entered stay out of it, and survive an edit to
  the room: `Room.keepingRuntime(of:)` returns a number only to a window of the same app.

## Adding a setting

First decide whether the setting should sync. Keep consent flags, content and
machine-specific state out. For a new `AppSettingsKey`, record the separate
[backup decision](backup.md#invariants) in `SettingsBackupCoverage`. For instance, the flight
number syncs through the folder but stays out of backups.

For a setting that should sync, follow these steps.

1. Add a `SettingsFileKey` case in pane order with the `section.name` path as its raw value.
2. Bind it in `SettingsFileSchema`. Use `SettingsFileRawValue` for an enum or `SettingsFileToken`
   when its spelling here differs from its raw value.
3. If the setting triggers an effect, observe it through `AppCore.track` so a sync works
   even when the pane is closed.
