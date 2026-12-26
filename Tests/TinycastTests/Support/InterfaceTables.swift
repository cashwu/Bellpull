import Foundation
import Testing

@testable import Tinycast

/// The compiled Traditional Chinese and English tables, read without changing the host's language.
struct InterfaceTables {
    let localized: [String: String]
    let english: [String: String]
    let text: EnglishInterfaceText

    init() throws {
        localized = try Self.table("zh-Hant")
        english = try Self.table("en")
        text = EnglishInterfaceText(localized: localized, english: english)
    }

    /// What the Traditional Chinese interface shows for a key, with its one argument filled in.
    func shown(
        _ key: String, _ argument: String? = nil, sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> String {
        let value = try #require(localized[key], "\(key) has no translation", sourceLocation: sourceLocation)
        return argument.map { value.replacingOccurrences(of: "%@", with: $0) } ?? value
    }

    /// Every translation of an English text, whichever key carries it.
    func translations(ofEnglish title: String) -> [String] {
        localized.compactMap { key, value in (english[key] ?? key) == title ? value : nil }
    }

    private static func table(_ language: String) throws -> [String: String] {
        let url = try #require(
            Bundle.tinycast.url(
                forResource: "Localizable", withExtension: "strings", subdirectory: nil,
                localization: language))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try #require(plist as? [String: String])
    }
}
