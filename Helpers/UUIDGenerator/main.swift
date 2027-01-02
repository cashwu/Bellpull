import BellpullKit
import CryptoKit
import Foundation

private let alphabet = Array("0123456789abcdefghjkmnpqrstvwxyz".utf8)

private func base32(_ value: UInt128) -> String {
    String(decoding: (0..<26).reversed().map { alphabet[Int((value >> ($0 * 5)) & 31)] }, as: UTF8.self)
}

private func validPrefix(_ prefix: String) -> Bool {
    !prefix.isEmpty && prefix.utf8.count <= 63 && !prefix.hasPrefix("_") && !prefix.hasSuffix("_")
        && prefix.utf8.allSatisfy { (97...122).contains($0) || $0 == 95 }
}

private func validatedUUID(_ text: String) -> UUID? {
    guard let uuid = UUID(uuidString: text) else { return nil }
    let bytes = uuid.uuid
    // The previous uuid package also accepts the nil and max sentinel values.
    guard (1...8).contains(bytes.6 >> 4) && bytes.8 >> 6 == 2 else {
        return text == "00000000-0000-0000-0000-000000000000"
            || text.lowercased() == "ffffffff-ffff-ffff-ffff-ffffffffffff" ? uuid : nil
    }
    return uuid
}

private func formatted(_ text: String) throws(UUIDCommand.Failure) -> String {
    let digits = String(decoding: text.utf8.filter {
        (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
    }, as: UTF8.self)
    guard digits.count == 32 else { throw .uuid }
    var output = ""
    for (index, digit) in digits.enumerated() {
        if [8, 12, 16, 20].contains(index) { output.append("-") }
        output.append(digit)
    }
    return output
}

private func hex(_ value: UInt128) -> String {
    let digits = String(value, radix: 16)
    return String(repeating: "0", count: 32 - digits.count) + digits
}

private func parse(_ text: String) throws(UUIDCommand.Failure) -> String {
    guard text.utf8.allSatisfy({ $0 < 128 }) else { throw .typeID }
    let parts = text.lowercased().split(separator: "_", omittingEmptySubsequences: false)
    guard let suffix = parts.last, suffix.utf8.count == 26,
        parts.count == 1 || validPrefix(parts.dropLast().joined(separator: "_"))
    else { throw .typeID }
    var value: UInt128 = 0
    for (i, byte) in suffix.utf8.enumerated() {
        guard let digit = alphabet.firstIndex(of: byte), i != 0 || digit < 8 else { throw .typeID }
        value = (value << 5) | UInt128(digit)
    }
    return try formatted(hex(value))
}

private func execute(_ input: UUIDCommand) throws(UUIDCommand.Failure) -> [String] {
    let args = input.arguments
    let command = input.command
    func casing(_ text: String) -> String { input.uppercase ? text.uppercased() : text }
    switch command {
    case "viewHistory": return []
    case "formatUuid": return [try formatted(args["uuid"] ?? "")]
    case "parseTypeID": return [try parse(args["typeID"] ?? "")]
    case "packTypeID":
        guard let prefix = args["suffix"], validPrefix(prefix) else { throw .prefix }
        guard let text = args["uuid"], validatedUUID(text) != nil,
            let value = UInt128(text.replacingOccurrences(of: "-", with: ""), radix: 16)
        else { throw .uuid }
        return [casing(prefix + "_" + base32(value))]
    case "generate", "generateV5", "generateV7", "generateTypeID", "generateUlid": break
    default: throw .unknown
    }
    let key = command == "generateUlid" ? "numberOfULIDsToGenerate" : "numberOfUUIDsToGenerate"
    let raw = (args[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    guard raw.utf8.allSatisfy({ (48...57).contains($0) }), let count = Int(raw.isEmpty ? "1" : raw),
        (1...10000).contains(count)
    else { throw .count }
    if command == "generateV5" {
        guard let name = args["name"], !name.isEmpty else { throw .name }
        guard let namespace = validatedUUID(input.namespace) else { throw .namespace }
        // UUID v5 specifies SHA-1 over the namespace bytes and the UTF-8 name.
        var bytes = withUnsafeBytes(of: namespace.uuid) { Data($0) }
        bytes.append(contentsOf: name.utf8)
        var digest = Array(Insecure.SHA1.hash(data: bytes).prefix(16))
        digest[6] = (digest[6] & 15) | 0x50
        digest[8] = (digest[8] & 63) | 0x80
        let value = digest.withUnsafeBytes { $0.loadUnaligned(as: uuid_t.self) }
        return Array(repeating: casing(UUID(uuid: value).uuidString.lowercased()), count: count)
    }
    let prefix = args["prefix"] ?? ""
    if command == "generateTypeID", !validPrefix(prefix) { throw .prefix }
    var results = [String]()
    var last: UInt128 = 0
    for _ in 0..<count {
        if command == "generate" {
            results.append(casing(UUID().uuidString.lowercased()))
            continue
        }
        let millis = UInt128(Date().timeIntervalSince1970 * 1000)
        let timestamp = millis << 80
        let random = UInt128.random(in: 0..<(1 << 80))
        if command == "generateUlid" {
            last = timestamp <= last ? last + 1 : timestamp | random
            results.append(base32(last).uppercased())
            continue
        }
        // Increment the 74-bit payload before inserting the fixed version and variant bits.
        let start = millis << 74
        last = start <= last ? last + 1 : start | (random >> 6)
        let value = ((last >> 74) << 80) | (((last >> 62) & 0xfff) << 64)
            | (last & 0x3fff_ffff_ffff_ffff) | 0x7000_8000_0000_0000_0000
        if command == "generateTypeID" {
            results.append(casing(prefix + "_" + base32(value)))
        } else {
            results.append(casing(input.base32 ? base32(value) : try formatted(hex(value))))
        }
    }
    return results
}

try UUIDCommand.run(execute)
