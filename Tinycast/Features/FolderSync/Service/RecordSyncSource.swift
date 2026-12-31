import Foundation

@MainActor
final class RecordSyncSource<Record: Codable & Identifiable & Sendable>: SyncSource where Record.ID == UUID {
    private let records: () -> [Record]?
    private let save: (Record) -> Bool
    private let remove: (UUID) -> Bool

    /// `records` is nil while unavailable; `save` and `remove` report whether the write landed.
    init(
        records: @escaping () -> [Record]?, save: @escaping (Record) -> Bool,
        remove: @escaping (UUID) -> Bool
    ) {
        self.records = records
        self.save = save
        self.remove = remove
    }

    func observe() {
        _ = records()
    }

    func snapshot() async -> [String: String]? {
        records().map {
            SyncPayload.snapshot(Dictionary(uniqueKeysWithValues: $0.map { (Self.key($0.id), $0) }))
        }
    }

    func payload(for key: String) async -> Data? {
        records()?.first { Self.key($0.id) == key }.flatMap(SyncPayload.encode)
    }

    func apply(_ changes: SyncChanges) async -> Set<String> {
        var deferred: Set<String> = []
        for (key, payload) in changes.upserts {
            guard let record = SyncPayload.decode(Record.self, from: payload) else { continue }
            if !save(record) { deferred.insert(key) }
        }
        for key in changes.deletions {
            guard let id = UUID(uuidString: key), records()?.contains(where: { $0.id == id }) == true else {
                continue
            }
            if !remove(id) { deferred.insert(key) }
        }
        return deferred
    }

    private static func key(_ id: UUID) -> String { id.uuidString.lowercased() }
}
