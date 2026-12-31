import Foundation
import Testing

@testable import Bellpull

extension BackupSuite {
    @Suite("Settings")
    struct SettingsBackupTests {
        @Test @MainActor func importReportCarriesOnlyAffectedFeaturesAcrossProcesses() throws {
            var summary = BackupApplier.Summary()
            let empty = BackupActions.report(summary)
            #expect(empty.setup.isEmpty && empty.skipped.isEmpty)
            let conflict = BackupReport.Skipped(reason: "taken", destination: .pane(.windowManagement))
            summary.settings = SettingsBackup.ApplySummary(
                conflicts: [conflict], missingTargets: 1, setup: [.hyperKey], quicklinks: 1,
                windowLayouts: 1, windowRooms: 2)
            summary.notes = 3
            summary.duplicateSnippets = 1
            let report = BackupActions.report(summary)
            #expect(
                report.setup == [
                    .pane(.notes), .pane(.snippets), .pane(.quicklinks), .pane(.windowManagement), .hyperKey
                ])
            let reasons = ["Shortcuts with missing targets: 1", "taken", "Duplicates: 1"]
            #expect(report.skipped.map(\.reason) == reasons)
            #expect(report.skipped.compactMap(\.destination) == [.pane(.windowManagement)])
            let data = try JSONEncoder().encode(SettingsHandoff.backupReport(report))
            let decoded = try JSONDecoder().decode(SettingsHandoff.self, from: data)
            guard case .backupReport(let received) = decoded else {
                Issue.record("Expected an import report")
                return
            }
            #expect(received == report)
        }

        @Test(arguments: ["zh-Hans", "de"])
        @MainActor func removedLanguageIsSkippedWhileOtherSettingsApply(_ removed: String) throws {
            let preferences = try ScratchDefaults("removed-language")
            let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            settings.language = .chineseTraditional
            #expect(settings.interfaceSize != .large)
            var data = SettingsBackup.SettingsData()
            data.language = removed
            data.interfaceSize = InterfaceSize.large.rawValue
            #expect(SettingsBackup().applySettings(data, to: settings) == 1)
            #expect(settings.language == .chineseTraditional)
            #expect(settings.interfaceSize == .large)

            data.language = AppLanguage.english.rawValue
            #expect(SettingsBackup().applySettings(data, to: settings) == 2)
            #expect(settings.language == .english)
        }

        @Test(arguments: ["automaticallyCheckForUpdates", "supportReminders"])
        @MainActor func aBackupWithASettingThatWasRemovedStillRestores(_ removed: String) throws {
            let old = Data(#"{"settings":{"\#(removed)":false,"showInMenuBar":false}}"#.utf8)
            let backup = try JSONDecoder().decode(SettingsBackup.self, from: old)
            let data = try #require(backup.settings)
            let preferences = try ScratchDefaults("removed-setting")
            let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            #expect(settings.showInMenuBar)
            #expect(SettingsBackup().applySettings(data, to: settings) == 1)
            #expect(!settings.showInMenuBar)
            #expect(preferences.defaults.object(forKey: removed) == nil)
        }

        @Test(arguments: ["extension-command:hello/tasks", "flightTracker"])
        @MainActor func aBackupWithARemovedCardRestoresItsOtherCards(_ removed: String) throws {
            let old = Data(
                #"""
                {"settings":{"showInMenuBar":false,"widgetLayout":{"slots":[
                  {"kind":"\#(removed)","span":6},{"kind":"agenda","span":6}],
                  "hidden":false,"hideTitles":true,"zones":["Asia/Taipei"]}},
                 "favoriteApps":["extension-command:hello/greet","com.apple.Safari"]}
                """#.utf8)
            let backup = try JSONDecoder().decode(SettingsBackup.self, from: old)
            let preferences = try ScratchDefaults("removed-card")
            let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            #expect(SettingsBackup().applySettings(try #require(backup.settings), to: settings) == 2)
            #expect(settings.widgetLayout.slots == [.init(kind: .agenda, span: 12)])
            #expect(settings.widgetLayout.zones == ["Asia/Taipei"])
            #expect(backup.favoriteApps?.last == "com.apple.Safari")
        }

        @Test @MainActor func reviewSeparatesConsentPermissionsAndOptionalResults() throws {
            let preferences = try ScratchDefaults("import-review")
            let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            let visibility = VisibilityStore(defaults: preferences.defaults)
            func review(
                _ feature: SetupFeature, access: Bool = true,
                index: FileIndexer.Status = .building(items: 1), hyper: HyperKeyManager.Status = .active,
                modifierTapsNeedAccessibility: Bool = false
            ) -> Bool {
                feature.needsReview(
                    settings: settings, visibility: visibility, hasAppControl: access,
                    fileIndex: index, hyperKey: hyper,
                    modifierTapsNeedAccessibility: modifierTapsNeedAccessibility)
            }
            #expect(review(.pane(.snippets)))
            #expect(!settings.snippetsEnabled)
            settings.snippetsEnabled = true
            #expect(review(.pane(.snippets), access: false))
            #expect(!review(.pane(.snippets)))
            settings.fileSearchEnabled = true
            settings.fileSearchShowInLauncher = false
            #expect(review(.pane(.fileSearch)))
            settings.fileSearchShowInLauncher = true
            #expect(review(.pane(.fileSearch), index: .needsAccess))
            #expect(!review(.pane(.fileSearch)))
            settings.hyperKey = .capsLock
            #expect(review(.hyperKey, hyper: .needsAccessibility))
            #expect(!review(.hyperKey))
            #expect(review(.modifierShortcuts, modifierTapsNeedAccessibility: true))
            #expect(!review(.modifierShortcuts, access: false))
        }

        @Test func everyPreferenceIsClassifiedExactlyOnce() {
            let keys = Set(AppSettingsKey.allCases.map(\.rawValue))
            let mirrored = SettingsBackupCoverage.mirrored.values.map(\.rawValue)
            let excluded = Set(SettingsBackupCoverage.deliberatelyExcluded.keys)
            #expect(keys.subtracting(mirrored).subtracting(excluded).isEmpty)
            #expect(excluded.subtracting(keys).isEmpty)
            #expect(excluded.isDisjoint(with: mirrored))
            #expect(Dictionary(grouping: mirrored, by: { $0 }).filter { $0.value.count > 1 }.keys.isEmpty)
        }

        @Test(arguments: [
            ("fileSearchEnabled", AppSettingsKey.fileSearchEnabled),
            ("fileSearchScopes", .fileSearchScopes),
            ("fileSearchIgnorePatterns", .fileSearchIgnorePatterns),
            ("fileSearchRemovedDefaultPatterns", .fileSearchRemovedDefaultPatterns),
            ("fileSearchTerminal", .fileSearchTerminal),
            ("screenshotFolders", .screenshotFolders),
            ("screenshotDefaultAction", .screenshotDefaultAction),
            ("notesEnabled", .notesEnabled),
            ("compactBarCommands", .compactBarCommands),
            ("showWidgetsInCompactMode", .showWidgetsInCompactMode),
            ("notesRendersMarkdown", .notesRendersMarkdown),
            ("notesShowsFormattingBar", .notesShowsFormattingBar),
            ("notesShowsInMenuBar", .notesShowsInMenuBar),
            ("clipboardEnabled", .clipboardEnabled),
            ("emojiEnabled", .emojiEnabled),
            ("emojiGridColumns", .emojiGridColumns)
        ])
        func backedUpFieldsReadTheMatchingPreference(_ field: String, _ key: AppSettingsKey) {
            #expect(SettingsBackupCoverage.mirrored[field] == key)
        }

        @Test(arguments: [
            AppSettingsKey.snippetsEnabled, .calendarEnabled, .autoJoinMeetings,
            .cameraPreview, .quickActionsEnabled, .allowedDeepLinks, .screenshotsEnabled
        ])
        func capabilityGrantsStayOutOfBackups(_ key: AppSettingsKey) {
            #expect(SettingsBackupCoverage.deliberatelyExcluded[key.rawValue] != nil)
            #expect(!SettingsBackupCoverage.mirrored.values.contains(key))
        }

        @Test(arguments: SettingsBackupCoverage.deliberatelyExcluded.sorted { $0.key < $1.key })
        func eachExclusionExplainsItsReason(_ key: String, _ reason: String) {
            let trimmed = reason.trimmingCharacters(in: .whitespaces)
            #expect(trimmed.count > key.count)
            #expect(trimmed.contains(" "))
        }

        @Test func externalFieldsHaveNoPreferenceKeyOrMirror() {
            let external = Set(SettingsBackupCoverage.externallySourced.keys)
            #expect(external.isDisjoint(with: SettingsBackupCoverage.mirrored.keys))
            #expect(external.isDisjoint(with: AppSettingsKey.allCases.map(\.rawValue)))
        }
    }
}
