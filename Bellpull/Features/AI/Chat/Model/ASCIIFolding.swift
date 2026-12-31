import Foundation

extension String {
    /// The first match ignoring the case of ASCII letters alone, as SQLite's `lower` does. Foundation's
    /// case-insensitive search takes a hundred times as long, and a chat search reads whole histories.
    func rangeFoldingASCII(of needle: String) -> Range<String.Index>? {
        let needle = needle.utf8.map(Self.folded)
        guard let first = needle.first else { return nil }
        let start: Int?? = utf8.withContiguousStorageIfAvailable { bytes in
            guard bytes.count >= needle.count else { return nil }
            return (0...(bytes.count - needle.count)).first { offset in
                Self.folded(bytes[offset]) == first
                    && needle.indices.allSatisfy { Self.folded(bytes[offset + $0]) == needle[$0] }
            }
        }
        // A bridged string keeps no UTF-8 to read in place.
        guard let start else {
            return range(of: String(decoding: needle, as: UTF8.self), options: .caseInsensitive)
        }
        guard let start else { return nil }
        let lower = utf8.index(startIndex, offsetBy: start)
        return lower..<utf8.index(lower, offsetBy: needle.count)
    }

    private static func folded(_ byte: UInt8) -> UInt8 {
        (0x41...0x5A).contains(byte) ? byte | 0x20 : byte
    }
}
