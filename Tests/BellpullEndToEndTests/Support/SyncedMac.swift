import Foundation
import Testing

/// Another Mac in the synced folder, to change a setting while the app under test runs.
struct SyncedMac {
    private static let id = UUID().uuidString

    let home: URL

    static func folder(in home: URL) -> URL {
        home.appending(path: "Synced", directoryHint: .isDirectory)
    }

    static func makeFolder(_ support: URL) throws {
        let home = support.appending(path: "../../..", directoryHint: .isDirectory).standardizedFileURL
        try FileManager.default.createDirectory(at: folder(in: home), withIntermediateDirectories: true)
    }

    /// A change made before the app has joined would be part of what it starts from.
    func waitUntilJoined(sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while !hasJoined, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        try #require(hasJoined, sourceLocation: sourceLocation)
    }

    /// Publishes one setting, by its `section.name` path, as edited now.
    func set(_ path: String, to value: Bool) throws {
        let names = path.split(separator: ".").map(String.init)
        try #require(names.count == 2)
        let time = Int64(Date().timeIntervalSince1970 * 1000)
        let item = Document.Item(
            source: "settings", key: path, stamp: .init(kind: "edit", time: time, deviceID: Self.id),
            payload: try JSONEncoder().encode([names[0]: [names[1]: value]]))
        let document = Document(
            schemaVersion: 1, deviceID: Self.id, deviceName: "Another Mac", items: [item])
        try JSONEncoder().encode(document)
            .write(to: published.appending(path: "\(Self.id).json"), options: .atomic)
    }

    private var published: URL {
        Self.folder(in: home).appending(path: EndToEnd.bundleID, directoryHint: .isDirectory)
    }

    private var hasJoined: Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: published.path)) ?? []
        return names.contains { $0.hasSuffix(".json") }
    }

    private struct Document: Encodable {
        struct Item: Encodable {
            struct Stamp: Encodable {
                let kind: String
                let time: Int64
                let deviceID: String
            }
            let source: String
            let key: String
            let stamp: Stamp
            let payload: Data
        }
        let schemaVersion: Int
        let deviceID: String
        let deviceName: String
        let items: [Item]
    }
}
