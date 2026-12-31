import Foundation
import Testing

@testable import Tinycast

@MainActor
struct RaycastExtensionImageSizeTests {
    static func hint(_ text: String) -> RaycastExtensionImageSize? {
        RaycastExtensionImageSize(url: URL(string: text)!)
    }
}
