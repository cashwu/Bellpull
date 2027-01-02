import BellpullKit
import Foundation

struct SafariEnvironment {
    typealias Tab = SafariCommand.Tab

    enum Operation: Equatable, Sendable {
        case add(String), open(String), openWindow(String), search(String), window, privateWindow, reopen
        case select(Tab), close(Tab), duplicate(Tab), closeOthers(Tab)
    }

    var library: URL
    var tabs: @MainActor (Bool) async throws -> [Tab]
    var perform: @MainActor (Bool, Operation, [Tab]) async throws -> Void
    var clipboard: @MainActor () -> String?
    var copy: @MainActor (String, String?) -> Bool
    var clean: @MainActor (String) async -> String?
    var quicklink: @MainActor (String, String) -> Void = { _, _ in }
    var confirm: @MainActor (String, Int) async -> Bool
}
