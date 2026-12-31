import Foundation
import Testing

@testable import Bellpull

extension SettingsSuite {
    @MainActor
    @Suite("Settings Format")
    struct SettingsFileTests {
        @Test(arguments: SettingsFileKey.allCases)
        func eachKeyHasOneSectionAndOneName(_ key: SettingsFileKey) {
            #expect(key.rawValue.split(separator: ".", omittingEmptySubsequences: false).count == 2)
            #expect(!key.section.isEmpty)
            #expect(!key.name.isEmpty)
        }

        @Test func eachSectionOccupiesOneRunOfKeys() {
            var runs: [String] = []
            for key in SettingsFileKey.allCases where runs.last != key.section {
                runs.append(key.section)
            }
            #expect(runs.count == Set(runs).count)
        }

        @Test(arguments: [
            "snippets.enabled", "calendar.enabled", "calendar.autoJoinMeetings",
            "calendar.cameraPreview", "quickActions.enabled", "ai.mcpEnabled", "mcp.enabled",
            "clipboard.textSearchEnabled", "dictation.enabled", "screenshots.enabled"
        ])
        func capabilityGrantsHaveNoFileKey(_ path: String) {
            #expect(SettingsFileKey(rawValue: path) == nil)
        }

        @Test(arguments: [(SettingsFileJSON.bool(false), false), (1, nil), ("true", nil)])
        func booleansRequireAJSONBoolean(_ json: SettingsFileJSON, _ expected: Bool?) {
            #expect(Bool(settingsJSON: json) == expected)
        }

        @Test(arguments: [(30 as SettingsFileJSON, 30), (.number(1.5), nil), ("30", nil)])
        func integersRequireAWholeJSONNumber(_ json: SettingsFileJSON, _ expected: Int?) {
            #expect(Int(settingsJSON: json) == expected)
        }

        @Test func stringsPreserveUnicodeAndSlashes() {
            #expect(String(settingsJSON: "é/x") == "é/x")
        }

        @Test(arguments: [
            (SettingsFileJSON.array(["a", "b"]), ["a", "b"] as [String]?),
            (.array(["a", 1]), nil)
        ])
        func everyListElementMustDecode(_ json: SettingsFileJSON, _ expected: [String]?) {
            #expect([String](settingsJSON: json) == expected)
        }

        @Test(arguments: [(SettingsFileJSON.null, String??.some(nil)), ("x", .some("x")), (1, nil)])
        func optionalValuesDistinguishNullFromAnInvalidType(_ json: SettingsFileJSON, _ expected: String??) {
            #expect(String?(settingsJSON: json) == expected)
        }

        @Test func absentOptionalValuesWriteNull() {
            #expect((nil as String?).settingsJSON == .null)
        }

        @Test(arguments: [("mint" as SettingsFileJSON, Flavor.mint), ("chocolate", nil)])
        private func rawEnumsAcceptOnlyDeclaredValues(_ json: SettingsFileJSON, _ expected: Flavor?) {
            #expect(Flavor(settingsJSON: json) == expected)
        }

        @Test func rawEnumsWriteTheirRawValue() {
            #expect(Flavor.vanilla.settingsJSON == "vanilla")
        }

        @Test(arguments: [(7 as SettingsFileJSON, Retention.week), ("forever", .forever), (-1, nil)])
        private func tokenEnumsAcceptOnlyTheirFileSpelling(_ json: SettingsFileJSON, _ expected: Retention?) {
            #expect(Retention(settingsJSON: json) == expected)
        }

        @Test func tokenEnumsWriteTheirFileSpelling() {
            #expect(Retention.forever.settingsJSON == "forever")
        }

        @Test func rendererOrdersKeysAndUsesTwoSpaceIndents() throws {
            let expected = """
                {
                  "general": {
                    "showInMenuBar": true,
                    "popToRootSeconds": 5,
                    "escapeKeyBehavior": "say \\"hi\\"\\\\ / é\\n\\t\\u0001",
                    "autoSwitchInputSource": null
                  },
                  "applications": {
                    "searchScopes": [
                      "/Applications",
                      "~/Applications"
                    ]
                  },
                  "fileSearch": {
                    "ignorePatterns": []
                  },
                  "windowManagement": {
                    "gap": -1.5,
                    "customSizes": {}
                  }
                }

                """
            let rendered = try #require(
                String(bytes: SettingsFileFormat.render(Self.values), encoding: .utf8))
            #expect(rendered == expected)
        }

        @Test(arguments: [
            #"{"general":{"automaticallyCheckForUpdates":true,"showInMenuBar":false}}"#,
            #"{"general":{"showInMenuBat":true,"showInMenuBar":false}}"#,
            #"{"bogus": {}, "general": {"showInMenuBar": false}, "notes": 3}"#
        ])
        func whatThisVersionDoesNotHaveIsPassedOver(_ text: String) {
            #expect(SettingsFileFormat.parse(Data(text.utf8)) == [.showInMenuBar: false])
        }

        @Test func renderedValuesRoundTrip() {
            #expect(SettingsFileFormat.parse(SettingsFileFormat.render(Self.values)) == Self.values)
        }

        @Test(arguments: ["{\n  \"general\": x\n}", "[1]", ""])
        func textThatIsNotAnObjectIsRejected(_ text: String) {
            #expect(SettingsFileFormat.parse(Data(text.utf8)) == nil)
        }

        @Test(arguments: [
            (
                [SettingsFileIssue.invalidEntry(.windowRooms, "a"), .invalidValue(.windowGap)],
                "“windowManagement.rooms”: a (+1 more)"
            ),
            ([], nil)
        ])
        func summaryShowsTheFirstIssueAndCountsTheRest(_ issues: [SettingsFileIssue], _ expected: String?) {
            #expect(SettingsFileIssue.summary(issues) == expected)
        }

        @Test func notesDefaultToApplicationSupport() throws {
            let scratch = try ScratchDirectory()
            let folder = AppPaths.contentFolder(nil, named: "Notes", applicationSupport: scratch.url)
            #expect(folder == scratch.url.appending(path: "Notes", directoryHint: .isDirectory))
        }

        @Test func contentFolderExpandsATilde() throws {
            let scratch = try ScratchDirectory()
            let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
            let folder = AppPaths.contentFolder(
                "~/Dotfiles/notes", named: "Notes", applicationSupport: scratch.url)
            #expect(folder.path == home + "/Dotfiles/notes")
        }

        @Test(arguments: ["notes", "~notes"])
        func relativeFolderPathsAreRejected(_ path: String) {
            #expect(!AppPaths.isFolderPath(path))
        }

        @Test func contentFolderFollowsASymlink() throws {
            let scratch = try ScratchDirectory()
            let target = scratch.url.appending(path: "dotfiles/snippets")
            let link = scratch.url.appending(path: "Snippets")
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

            let folder = AppPaths.contentFolder(link.path, named: "Snippets", applicationSupport: scratch.url)
            #expect(folder.path == target.resolvingSymlinksInPath().path)
        }

        @Test func choosingTheDefaultFolderClearsTheOverride() throws {
            let scratch = try ScratchDirectory()
            let folder = AppPaths.contentFolder(nil, named: "Snippets", applicationSupport: scratch.url)
            #expect(
                AppPaths.contentFolderSetting(for: folder, named: "Snippets", applicationSupport: scratch.url)
                    == nil)
        }

        @Test func choosingAFolderUnderHomeStoresATildeRelativePath() throws {
            let scratch = try ScratchDirectory()
            let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
            let folder = URL(filePath: home + "/Dotfiles/snippets")
            #expect(
                AppPaths.contentFolderSetting(for: folder, named: "Snippets", applicationSupport: scratch.url)
                    == "~/Dotfiles/snippets")
        }

        private static let values: [SettingsFileKey: SettingsFileJSON] = [
            .customWindowSizes: .object([]),
            .autoSwitchInputSource: .null,
            .searchScopes: .array(["/Applications", "~/Applications"]),
            .showInMenuBar: true,
            .escapeKeyBehavior: "say \"hi\"\\ / é\n\t\u{01}",
            .fileSearchIgnorePatterns: .array([]),
            .popToRootTimeout: 5,
            .windowGap: .number(-1.5)
        ]

        private enum Flavor: String, SettingsFileRawValue {
            case vanilla, mint
        }

        private enum Retention: Int, SettingsFileToken {
            case week = 7
            case forever = -1

            var settingsToken: SettingsFileJSON {
                switch self {
                case .week: 7
                case .forever: "forever"
                }
            }
        }
    }
}
