import Foundation
import Testing

/// A preferences domain of the test's own, gone when the test lets go of it.
final class ScratchDefaults {
    let defaults: UserDefaults
    let name: String

    init(_ label: String = "defaults") throws {
        name = "bellpull-tests-\(label)-\(UUID().uuidString)"
        defaults = try #require(InMemoryDefaults(domain: name))
    }
}

/// Keeps its own domain in memory. cfprefsd holds a directory open for every domain written in the last
/// few seconds, so a suite that writes hundreds can exhaust it and stop every app from saving its settings.
/// It also writes a deleted plist back, empty. Of the calls on a whole domain only
/// `persistentDomain(forName:)` is covered: don't use the others, which reach the real domain.
private final class InMemoryDefaults: UserDefaults, @unchecked Sendable {
    /// Launch arguments win over any domain.
    private static let argumentKeys = Set(
        UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain).keys)

    private let domain: String
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init?(domain: String) {
        self.domain = domain
        super.init(suiteName: domain)
    }

    // The typed getters and setters all go through these three.

    override func object(forKey key: String) -> Any? {
        guard !Self.argumentKeys.contains(key) else { return super.object(forKey: key) }
        return lock.withLock { values[key] } ?? super.object(forKey: key)
    }

    override func set(_ value: Any?, forKey key: String) {
        guard let value else { return removeObject(forKey: key) }
        precondition(
            PropertyListSerialization.propertyList(value, isValidFor: .binary),
            "UserDefaults stores only property lists")
        let copy = CFPropertyListCreateDeepCopy(nil, value as CFPropertyList, 0)
        lock.withLock { values[key] = copy }
        announceChange()
    }

    override func removeObject(forKey key: String) {
        lock.withLock { values[key] = nil }
        announceChange()
    }

    override func persistentDomain(forName name: String) -> [String: Any]? {
        name == domain ? lock.withLock { values } : super.persistentDomain(forName: name)
    }

    private func announceChange() {
        NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: self)
    }
}
