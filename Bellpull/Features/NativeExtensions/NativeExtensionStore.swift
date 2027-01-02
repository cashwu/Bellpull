import Observation
import CryptoKit
import Foundation
import Security
import os

@MainActor @Observable final class NativeExtensionStore {
    struct Item: Codable, Equatable, Sendable {
        let id: String
        let generation: UUID
        let digest: Data
        var approved: Bool
        var command: String { "native " + id }
    }

    private(set) var items: [Item] = []
    private(set) var uuidApproved = false
    private var uuidApproval: URL { root.appending(path: "uuid-generator.approved") }

    func approveUUID(_ approved: Bool) throws {
        if approved {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try Data("approved".utf8).write(to: uuidApproval, options: .atomic)
        } else {
            try FileManager.default.removeItem(at: uuidApproval)
        }
        uuidApproved = approved
    }

    func canRunUUID() -> Bool {
        uuidApproved && (try? Data(contentsOf: uuidApproval)) == Data("approved".utf8)
    }

    private(set) var imageGrant: UUID?
    var imageApproval: URL { root.appending(path: "sips.approved") }

    private func readImageGrant() -> UUID? {
        guard let text = try? String(contentsOf: imageApproval, encoding: .utf8) else { return nil }
        return UUID(uuidString: text)
    }

    func approveImage(_ approved: Bool) throws {
        if approved {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let grant = UUID()
            try Data(grant.uuidString.utf8).write(to: imageApproval, options: .atomic)
            imageGrant = grant
        } else {
            try FileManager.default.removeItem(at: imageApproval)
            imageGrant = nil
        }
    }

    func canRunImage() -> Bool { imageGrant != nil && readImageGrant() == imageGrant }


    private(set) var safariGrant: UUID?
    private(set) var safariAIEnabled = false
    private var safariApproval: URL { root.appending(path: "safari.approved") }
    private var safariAI: URL { root.appending(path: "safari-title-ai") }

    private func readSafariGrant() -> UUID? {
        guard let text = try? String(contentsOf: safariApproval, encoding: .utf8) else { return nil }
        return UUID(uuidString: text)
    }

    func approveSafari(_ approved: Bool) throws {
        if approved {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let grant = UUID()
            try Data(grant.uuidString.utf8).write(to: safariApproval, options: .atomic)
            safariGrant = grant
        } else {
            try FileManager.default.removeItem(at: safariApproval)
            safariGrant = nil
        }
        safariAIEnabled = false
    }

    func canRunSafari() -> Bool { safariGrant != nil && readSafariGrant() == safariGrant }

    func canSendSafariTitle() -> Bool {
        guard let safariGrant, canRunSafari() else { return false }
        return (try? Data(contentsOf: safariAI)) == Data(safariGrant.uuidString.utf8)
    }

    func allowSafariAI(_ enabled: Bool) throws {
        guard let safariGrant, canRunSafari() else { throw CancellationError() }
        try Data((enabled ? safariGrant.uuidString : "").utf8).write(to: safariAI, options: .atomic)
        safariAIEnabled = enabled
    }

    private(set) var speedGrant: UUID?
    var speedtestApproved: Bool { speedGrant != nil }
    private func readSpeedGrant() -> UUID? {
        guard let value = try? String(contentsOf: speedtestApproval, encoding: .utf8) else { return nil }
        return UUID(uuidString: value)
    }
    private var speedtestApproval: URL { root.appending(path: "speedtest.approved") }

    private var speedConsent: URL { root.appending(path: "speedtest-consent") }

    func acceptedSpeedtest(_ version: String) -> Bool {
        guard let speedGrant, canRunSpeedtest() else { return false }
        return (try? Data(contentsOf: speedConsent)) == Data("\(speedGrant):\(version)".utf8)
    }

    func acceptSpeedtest(_ version: String) throws {
        guard let speedGrant, canRunSpeedtest() else { throw CancellationError() }
        try Data("\(speedGrant):\(version)".utf8).write(to: speedConsent, options: .atomic)
    }

    func approveSpeedtest(_ approved: Bool) throws {
        if !approved, FileManager.default.fileExists(atPath: speedConsent.path) {
            try FileManager.default.removeItem(at: speedConsent)
        }
        if approved {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let grant = UUID()
            try Data(grant.uuidString.utf8).write(to: speedtestApproval, options: .atomic)
            speedGrant = grant
        } else {
            try FileManager.default.removeItem(at: speedtestApproval)
            speedGrant = nil
        }
    }

    func canRunSpeedtest() -> Bool {
        speedtestApproved && readSpeedGrant() == speedGrant
    }

    private let root: URL
    private let verify: @Sendable (URL) throws -> String
    private var index: URL { root.appending(path: "installed.json") }

    init(root: URL, verify: @escaping @Sendable (URL) throws -> String) {
        self.root = root
        self.verify = verify
        reload()
    }

    func reload() {
        imageGrant = readImageGrant()
        safariGrant = readSafariGrant()
        safariAIEnabled = canSendSafariTitle()
        speedGrant = readSpeedGrant()
        uuidApproved = (try? Data(contentsOf: uuidApproval)) == Data("approved".utf8)
        items = (try? read()) ?? []
    }

    private func read() throws -> [Item] {
        do { return try JSONDecoder().decode([Item].self, from: Data(contentsOf: index)) }
        catch CocoaError.fileReadNoSuchFile { return [] }
    }

    private func save(_ next: [Item]) throws {
        try JSONEncoder().encode(next).write(to: index, options: .atomic)
        items = next
    }

    func install(_ file: URL) async throws {
        let generation = UUID()
        let destination = root.appending(path: generation.uuidString)
        do {
            let item = try await Self.stage(file, destination, generation, verify)
            try Task.checkCancellation()
            var next = try read()
            let old = next.first { $0.id == item.id }
            next.removeAll { $0.id == item.id }
            next.append(item)
            try save(next)
            if let old { try? FileManager.default.removeItem(at: root.appending(path: old.generation.uuidString)) }
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    @concurrent private static func stage(
        _ source: URL, _ url: URL, _ generation: UUID, _ verify: @Sendable (URL) throws -> String
    ) async throws -> Item {
        let fm = FileManager.default
        guard try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = try Data(contentsOf: source)
        try bytes.write(to: url, options: .withoutOverwriting)
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: url.path)
        return Item(id: try verify(url), generation: generation, digest: Data(SHA256.hash(data: bytes)), approved: false)
    }

    func setApproved(_ approved: Bool, for item: Item) throws {
        var next = try read()
        guard let i = next.firstIndex(of: item) else { throw CocoaError(.fileReadCorruptFile) }
        next[i].approved = approved
        try save(next)
    }

    func executable(for item: Item) async throws -> URL {
        guard item.approved, items.contains(item) else { throw CocoaError(.fileReadNoPermission) }
        let url = root.appending(path: item.generation.uuidString)
        try await Self.validate(url, item, verify)
        try Task.checkCancellation()
        guard try read().contains(item) else { throw CocoaError(.fileReadNoPermission) }
        return url
    }

    @concurrent private static func validate(
        _ url: URL, _ item: Item, _ verify: @Sendable (URL) throws -> String
    ) async throws {
        guard try verify(url) == item.id,
            try Data(SHA256.hash(data: Data(contentsOf: url))) == item.digest
        else { throw CocoaError(.fileReadCorruptFile) }
    }
}

enum NativeSignature {
    static func verify(_ url: URL) throws -> String {
        let flags = SecCSFlags()
        var host: SecCode?
        var hostCode: SecStaticCode?
        var hostInfo: CFDictionary?
        var code: SecStaticCode?
        var info: CFDictionary?
        var requirement: SecRequirement?
        let denied = CocoaError(.fileReadNoPermission)
        guard SecCodeCopySelf(flags, &host) == errSecSuccess, let host,
            SecCodeCopyStaticCode(host, flags, &hostCode) == errSecSuccess, let hostCode,
            SecCodeCopySigningInformation(hostCode, SecCSFlags(rawValue: kSecCSSigningInformation), &hostInfo) == errSecSuccess,
            let team = (hostInfo as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String,
            team.wholeMatch(of: /[A-Z0-9]{10}/) != nil,
            SecRequirementCreateWithString(
                "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\"" as CFString,
                flags, &requirement) == errSecSuccess, let requirement,
            SecStaticCodeCreateWithPath(url as CFURL, flags, &code) == errSecSuccess, let code,
            SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures), requirement) == errSecSuccess,
            SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
            let fields = info as? [String: Any],
            fields[kSecCodeInfoTeamIdentifier as String] as? String == team,
            let identifier = fields[kSecCodeInfoIdentifier as String] as? String,
            let match = identifier.wholeMatch(of: /com\.cash\.bellpull\.native\.([a-z][a-z0-9-]{0,62})/)
        else {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "Bellpull", category: "NativeSession")
                .error("Signature rejected (host: \(hostInfo != nil), requirement: \(requirement != nil), code: \(code != nil), info: \(info != nil))")
            throw NSError(domain: NSCocoaErrorDomain, code: denied.errorCode, userInfo: [
                NSLocalizedDescriptionKey: String(localized: "Check the file and make sure it was signed by the same team as Bellpull.")
            ])
        }
        return String(match.1)
    }
}
