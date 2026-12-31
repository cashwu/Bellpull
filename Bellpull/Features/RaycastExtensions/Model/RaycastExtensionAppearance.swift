import Foundation

struct RaycastExtensionAppearance: Codable, Equatable, Hashable, Sendable {
    var symbol: String

    static let fallback = RaycastExtensionAppearance(symbol: "puzzlepiece.extension")
}
