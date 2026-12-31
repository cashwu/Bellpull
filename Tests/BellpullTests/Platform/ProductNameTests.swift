import Foundation
import Testing

@testable import Bellpull

extension PlatformSuite {
    @Suite("Product Name")
    struct ProductNameTests {
        static let tables = ["Localizable.strings", "Localizable.stringsdict", "InfoPlist.strings"]

        /// Import still takes `.tinycast` files, and says so.
        private static func namesTheOldApp(_ text: String) -> Bool {
            text.replacing(".tinycast", with: "").localizedCaseInsensitiveContains("tinycast")
        }

        private static func strings(in value: Any) -> [String] {
            if let text = value as? String { return [text] }
            if let list = value as? [Any] { return list.flatMap(strings(in:)) }
            guard let table = value as? [String: Any] else { return [] }
            return table.flatMap { [$0.key] + strings(in: $0.value) }
        }

        @Test(arguments: ["en", "zh-Hant"], tables)
        func noInterfaceTextNamesTheOldApp(_ language: String, _ table: String) throws {
            let folder = try #require(Bundle.bellpull.url(forResource: language, withExtension: "lproj"))
            let data = try Data(contentsOf: folder.appending(path: table))
            let texts = Self.strings(in: try PropertyListSerialization.propertyList(from: data, format: nil))
            try #require(!texts.isEmpty)
            #expect(texts.filter(Self.namesTheOldApp) == [])
        }

        /// A translation may not name other file types than its key does.
        @Test func aTranslationNamesTheSameBackupFileAsItsKey() throws {
            let folder = try #require(Bundle.bellpull.url(forResource: "zh-Hant", withExtension: "lproj"))
            let data = try Data(contentsOf: folder.appending(path: "Localizable.strings"))
            let table = try #require(
                try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
            for type in [".bellpull", ".tinycast"] {
                let backups = table.filter { $0.key.contains(type) }
                try #require(!backups.isEmpty)
                #expect(backups.filter { !$0.value.contains(type) } == [:])
            }
        }

        @Test func theAssistantIsToldTheCurrentName() {
            #expect(AIPreamble.text.contains("built into Bellpull"))
            #expect(!Self.namesTheOldApp(AIPreamble.text))
        }

        /// Literals outside the catalogs, most of them sent to an installed AI command or a server.
        @Test func untranslatedLiteralsNameTheCurrentApp() throws {
            let registration = try JSONSerialization.jsonObject(
                with: MCPOAuthRequest.registration(redirectURI: "http://127.0.0.1/callback"))
            #expect((registration as? [String: Any])?["client_name"] as? String == "Bellpull")
            let prompts = [
                ClaudeWebSearch.safetyInstructions, ClaudeWebSearch.toolSafetyInstructions,
                InstalledAIKind.openCode.managedEnvironment.values.joined(),
                try OpenCodeMCPLaunch.configuration(
                    server: "server", url: "http://127.0.0.1", bearer: "token", tools: [])
            ]
            for prompt in prompts { #expect(prompt.contains("generating text inside Bellpull.")) }
            #expect(RaycastSymbolCategory.bundled.title == "Bellpull")
        }

        @Test func extensionErrorsNameTheCurrentApp() throws {
            let url = try #require(
                Bundle.bellpull.url(forResource: "RaycastRuntime.generated", withExtension: "js"))
            let script = try String(contentsOf: url, encoding: .utf8)
            #expect(script.contains("is not supported in Bellpull extensions"))
            #expect(!Self.namesTheOldApp(script))
        }

        /// Finder's Get Info and the About page state the same notice.
        @Test(arguments: ["en", "zh-Hant"])
        func theCopyrightNoticeIsTranslated(_ language: String) throws {
            let folder = try #require(Bundle.bellpull.url(forResource: language, withExtension: "lproj"))
            let strings = try #require(Bundle(url: folder))
            let about = strings.localizedString(
                forKey: "© 2026 Abue Ammar · Released under AGPL-3.0", value: nil, table: nil)
            let info = strings.localizedString(
                forKey: "NSHumanReadableCopyright", value: nil, table: "InfoPlist")
            #expect(info == about)
        }

        #if !SWIFT_PACKAGE
            @Test func theAppIsNamedBellpull() {
                #expect(Bundle.main.appDisplayName == "Bellpull Dev")
                #expect(Bundle.main.bundleURL.lastPathComponent == "Bellpull Dev.app")
                #expect(HelperExecutable.dictation.lastPathComponent == "Bellpull Dev Dictation")
            }

            /// Finder shows the default; the translations are keyed by it, one for each channel.
            @Test func theFinderServiceIsNamedAndTranslated() throws {
                let services = try #require(
                    Bundle.main.object(forInfoDictionaryKey: "NSServices") as? [[String: Any]])
                let item = try #require(services.first?["NSMenuItem"] as? [String: String])
                #expect(item["default"] == "Send to Bellpull Dev")
                let folder = try #require(Bundle.main.url(forResource: "zh-Hant", withExtension: "lproj"))
                let data = try Data(contentsOf: folder.appending(path: "ServicesMenu.strings"))
                let table = try PropertyListSerialization.propertyList(from: data, format: nil)
                #expect(
                    table as? [String: String] == [
                        "Send to Bellpull": "送到 Bellpull", "Send to Bellpull Dev": "送到 Bellpull Dev"
                    ])
            }

            /// The Info.plist text a missing translation falls back to.
            @Test func theInfoPlistTextNamesTheCurrentApp() throws {
                let info = try #require(Bundle.main.infoDictionary)
                let prompts = info.filter { $0.key.hasSuffix("UsageDescription") }.compactMap {
                    $0.value as? String
                }
                #expect(prompts.count == 6)
                #expect(prompts.allSatisfy { $0.contains("Bellpull") && !Self.namesTheOldApp($0) })
                let copyright = try #require(info["NSHumanReadableCopyright"] as? String)
                #expect(copyright.contains("© 2026 Abue Ammar") && !Self.namesTheOldApp(copyright))
                let types = try #require(info["UTExportedTypeDeclarations"] as? [[String: Any]])
                #expect(types.compactMap { $0["UTTypeDescription"] as? String } == ["Bellpull Backup"])
            }

            @Test("E14") func theOldLinksAreNotClaimed() throws {
                let types = try #require(
                    Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
                #expect(
                    types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
                        == ["bellpull-dev", "raycast", "com.raycast"])
                #expect(Bundle.main.bundleIdentifier == "com.cash.bellpull.dev")
            }
        #endif
    }
}
