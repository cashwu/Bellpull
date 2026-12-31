import Foundation
import Testing

@testable import Bellpull

@MainActor
struct RaycastExtensionImageSizeTests {
    static func hint(_ text: String) -> RaycastExtensionImageSize? {
        RaycastExtensionImageSize(url: URL(string: text)!)
    }
}
