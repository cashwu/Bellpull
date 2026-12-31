import CryptoKit
import Foundation

struct SyncChanges: Sendable {
    var upserts: [String: Data] = [:]
    var deletions: Set<String> = []

    var isEmpty: Bool { upserts.isEmpty && deletions.isEmpty }
}

@MainActor
protocol SyncSource: AnyObject, Sendable {
    /// Reads the observable state that changes whenever the items might have.
    func observe()
    /// Every item's key and version, or nil while the source can't speak for its data.
    func snapshot() async -> [String: String]?
    func payload(for key: String) async -> Data?
    /// Applies what arrived, and returns the keys it has to try again later.
    func apply(_ changes: SyncChanges) async -> Set<String>
}

/// The JSON every Codable payload travels as: sorted keys, so equal content is equal bytes.
enum SyncPayload {
    static func encode<Value: Encodable>(_ value: Value) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(value)
    }

    static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) -> Value? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    static func snapshot<Item: Encodable>(_ items: [String: Item]) -> [String: String] {
        items.compactMapValues { encode($0).map(SyncVersion.of) }
    }
}

/// A content version: equal bytes, equal version, on every Mac.
enum SyncVersion {
    static func of(_ data: Data) -> String {
        hex(SHA256.hash(data: data))
    }

    /// Lowercase hex without `String(format:)`, which costs a microsecond a byte on every key.
    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        let digits = Array("0123456789abcdef".utf8)
        let bytes = Array(bytes)
        return String(unsafeUninitializedCapacity: bytes.count * 2) { buffer in
            for (index, byte) in bytes.enumerated() {
                buffer[2 * index] = digits[Int(byte >> 4)]
                buffer[2 * index + 1] = digits[Int(byte & 0x0f)]
            }
            return bytes.count * 2
        }
    }
}
