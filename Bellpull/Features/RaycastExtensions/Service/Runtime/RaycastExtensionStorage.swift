import BellpullKit
import Foundation

/// One JSON file per extension: small, read whole at launch and written rarely.
@MainActor
final class RaycastExtensionStorage {
    private struct Store: Codable, Sendable, Equatable {
        var localStorage: [String: StoredValue] = [:]
        var caches: [String: [String: String]] = [:]
        var preferences: [String: StoredValue] = [:]
        /// A search-bar dropdown's `storeValue` pick — host UI state, so not `LocalStorage`.
        var accessoryValues: [String: String] = [:]
        /// Each command's `storeValue` form fields, as the JSON the runtime wrote.
        var formValues: [String: [String: String]] = [:]
        /// Each OAuth provider's token set, as the JSON the runtime wrote.
        var oauthTokens: [String: String] = [:]

        enum CodingKeys: String, CodingKey {
            case localStorage, caches, preferences, accessoryValues, formValues, oauthTokens
        }

        init() {}

        /// Each section decodes on its own: one absent key must not take an extension's whole
        /// store — API keys included — down with it, since a failed decode resets the file.
        init(from decoder: Decoder) throws {
            let store = try decoder.container(keyedBy: CodingKeys.self)
            localStorage =
                try store.decodeIfPresent([String: StoredValue].self, forKey: .localStorage) ?? [:]
            caches =
                try store.decodeIfPresent([String: [String: String]].self, forKey: .caches) ?? [:]
            preferences =
                try store.decodeIfPresent([String: StoredValue].self, forKey: .preferences) ?? [:]
            accessoryValues =
                try store.decodeIfPresent([String: String].self, forKey: .accessoryValues) ?? [:]
            formValues =
                try store.decodeIfPresent([String: [String: String]].self, forKey: .formValues) ?? [:]
            oauthTokens =
                try store.decodeIfPresent([String: String].self, forKey: .oauthTokens) ?? [:]
        }
    }

    /// `LocalStorage` accepts strings, numbers and booleans and must return them with their type.
    enum StoredValue: Codable, Sendable, Equatable {
        case string(String)
        case number(Double)
        case bool(Bool)

        var jsonValue: Any {
            switch self {
            case .string(let value): return value
            case .number(let value): return value
            case .bool(let value): return value
            }
        }

        init?(renderValue: RaycastRenderValue) {
            switch renderValue {
            case .string(let value): self = .string(value)
            case .number(let value): self = .number(value)
            case .bool(let value): self = .bool(value)
            default: return nil
            }
        }

        init(preference: RaycastExtensionPreferenceValue) {
            switch preference {
            case .string(let value): self = .string(value)
            case .number(let value): self = .number(value)
            case .bool(let value): self = .bool(value)
            case .application(let path): self = .string(path)
            }
        }

        var preferenceValue: RaycastExtensionPreferenceValue {
            switch self {
            case .string(let value): return .string(value)
            case .number(let value): return .number(value)
            case .bool(let value): return .bool(value)
            }
        }
    }

    private let directory: URL
    var onImageFailure: (() -> Void)?
    var onSafariFailure: (() -> Void)?
    var onSpeedtestFailure: (() -> Void)?
    private var stores: [String: Store] = [:]
    /// Writes are coalesced, so a busy `Cache` doesn't hit the disk per key.
    private var dirty: Set<String> = []
    var onUUIDStorageFailure: (() -> Void)?
    private var validatedUUID = false
    private var flushTask: Task<Void, Never>?

    init(directory: URL) {
        self.directory = directory
    }

    // MARK: - LocalStorage

    func localStorageValue(extension name: String, key: String) -> StoredValue? {
        store(for: name).localStorage[key]
    }

    func allLocalStorage(extension name: String) -> [String: StoredValue] {
        store(for: name).localStorage
    }

    func setLocalStorage(extension name: String, key: String, value: StoredValue) {
        mutate(name) { $0.localStorage[key] = value }
    }

    func removeLocalStorage(extension name: String, key: String) {
        mutate(name) { $0.localStorage.removeValue(forKey: key) }
    }

    func clearLocalStorage(extension name: String) {
        mutate(name) { $0.localStorage.removeAll() }
    }

    // MARK: - Search-bar dropdowns

    func accessoryValue(extension name: String, key: String) -> String? {
        store(for: name).accessoryValues[key]
    }

    func setAccessoryValue(extension name: String, key: String, value: String) {
        mutate(name) { $0.accessoryValues[key] = value }
    }

    // MARK: - Form fields

    func formValues(extension name: String, command: String) -> [String: String] {
        store(for: name).formValues[command] ?? [:]
    }

    func setFormValues(extension name: String, command: String, values: [String: String]) {
        mutate(name) { $0.formValues[command, default: [:]].merge(values) { $1 } }
    }

    // MARK: - Cache

    func caches(extension name: String) -> [String: [String: String]] {
        store(for: name).caches
    }

    /// `nil` removes the key; a `nil` key clears the namespace.
    func setCache(extension name: String, namespace: String, key: String?, value: String?) {
        mutate(name) { store in
            guard let key else {
                store.caches[namespace] = [:]
                return
            }
            var bucket = store.caches[namespace] ?? [:]
            if let value { bucket[key] = value } else { bucket.removeValue(forKey: key) }
            store.caches[namespace] = bucket
        }
    }

    func clearCache(extension name: String, namespace: String) {
        mutate(name) { $0.caches[namespace] = [:] }
    }

    // MARK: - OAuth tokens

    func oauthTokens(extension name: String, provider: String) -> String? {
        store(for: name).oauthTokens[provider]
    }

    /// `nil` signs the provider out.
    func setOAuthTokens(extension name: String, provider: String, tokens: String?) {
        mutate(name) { $0.oauthTokens[provider] = tokens }
    }

    // MARK: - Preferences

    func preference(extension name: String, key: String) -> RaycastExtensionPreferenceValue? {
        store(for: name).preferences[key]?.preferenceValue
    }

    func setPreference(extension name: String, key: String, value: RaycastExtensionPreferenceValue?) {
        if name == "speedtest" {
            do { _ = try speedStore() }
            catch { onSpeedtestFailure?(); return }
        }
        if name == "uuid-generator" {
            do {
                let original = try uuidStore()
                if !validatedUUID {
                    _ = try Self.decodeHistory(original.localStorage["uuidHistory"])
                    validatedUUID = true
                }
            } catch {
                onUUIDStorageFailure?()
                return
            }
        }
        mutate(name) { store in
            if let value {
                store.preferences[key] = StoredValue(preference: value)
            } else {
                store.preferences.removeValue(forKey: key)
            }
        }
    }

    /// Manifest defaults overlaid with the user's — what `getPreferenceValues()` sees.
    func resolvedPreferences(
        extension name: String, schemas: [RaycastExtensionPreferenceSchema]
    ) -> [String: RaycastExtensionPreferenceValue] {
        var resolved: [String: RaycastExtensionPreferenceValue] = [:]
        for schema in schemas {
            resolved[schema.name] = schema.runtimeValue(preference(extension: name, key: schema.name))
        }
        return resolved
    }

    /// A command with an unset required preference must not run.
    func missingRequiredPreferences(
        extension name: String, schemas: [RaycastExtensionPreferenceSchema]
    ) -> [RaycastExtensionPreferenceSchema] {
        schemas.filter { schema in
            guard schema.required else { return false }
            let value = preference(extension: name, key: schema.name) ?? schema.effectiveDefault
            if case .string(let text) = value { return text.isEmpty }
            return false
        }
    }

    func removeAll(extension name: String) {
        if name == "uuid-generator" { validatedUUID = false }
        stores.removeValue(forKey: name)
        try? FileManager.default.removeItem(at: fileURL(for: name))
    }

    // MARK: - Persistence

    private func store(for name: String) -> Store {
        if let existing = stores[name] { return existing }
        if name == "safari" || name == "sips" {
            do {
                let loaded = try Self.readStore(fileURL(for: name))
                stores[name] = loaded
                return loaded
            } catch {
                (name == "sips" ? onImageFailure : onSafariFailure)?()
                return Store()
            }
        }
        if name == "speedtest" {
            do { return try speedStore() }
            catch { onSpeedtestFailure?(); return Store() }
        }
        if name == "uuid-generator" {
            do { return try uuidStore() }
            catch { onUUIDStorageFailure?(); return Store() }
        }
        let loaded =
            (try? Data(contentsOf: fileURL(for: name)))
            .flatMap { try? JSONDecoder().decode(Store.self, from: $0) } ?? Store()
        stores[name] = loaded
        return loaded
    }

    private func mutate(_ name: String, _ body: (inout Store) -> Void) {
        var current = store(for: name)
        // A failed read returns defaults for display only. Never replace the original file.
        if name == "safari" || name == "sips", stores[name] == nil { return }
        body(&current)
        stores[name] = current
        dirty.insert(name)
        scheduleFlush()
    }

    private func scheduleFlush() {
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            self?.flush()
        }
    }

    func flush() {
        flushTask?.cancel()
        flushTask = nil
        let pending = dirty
        guard !pending.isEmpty else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        dirty.removeAll()
        for name in pending {
            guard let store = stores[name] else { continue }
            do { try JSONEncoder().encode(store).write(to: fileURL(for: name), options: .atomic) }
            catch {
                if name == "safari" || name == "sips" {
                    dirty.insert(name)
                    (name == "sips" ? onImageFailure : onSafariFailure)?()
                }
                if name == "speedtest" {
                    dirty.insert(name)
                    onSpeedtestFailure?()
                }
                if name == "uuid-generator" {
                    dirty.insert(name)
                    onUUIDStorageFailure?()
                }
            }
        }
    }

    private func fileURL(for name: String) -> URL {
        directory.appendingPathComponent("\(RaycastExtensionCatalog.safeName(name)).json")
    }
}

struct UUIDHistoryEntry: Codable, Equatable, Sendable {
    let uuid: String
    let timestamp: String
    let type: String
}

extension RaycastExtensionStorage {
    private nonisolated static func readStore(_ file: URL) throws -> Store {
        do { return try JSONDecoder().decode(Store.self, from: Data(contentsOf: file)) }
        catch CocoaError.fileReadNoSuchFile { return Store() }
    }

    private func uuidStore() throws -> Store {
        let name = "uuid-generator"
        if let current = stores[name] { return current }
        let current = try Self.readStore(fileURL(for: name))
        stores[name] = current
        return current
    }

    @concurrent private static func loadUUID(_ file: URL, cached: Store?) async throws -> Store {
        let current = try cached ?? readStore(file)
        _ = try decodeHistory(current.localStorage["uuidHistory"])
        return current
    }

    func prepareUUID() async throws {
        guard !validatedUUID else { return }
        let name = "uuid-generator"
        let loaded = try await Self.loadUUID(fileURL(for: name), cached: stores[name])
        try Task.checkCancellation()
        if stores[name] == nil { stores[name] = loaded }
        validatedUUID = true
    }

    func uuidHistory() async throws -> [UUIDHistoryEntry] {
        try await prepareUUID()
        return try await Self.history(try uuidStore().localStorage["uuidHistory"])
    }

    @concurrent private static func history(_ value: StoredValue?) async throws -> [UUIDHistoryEntry] {
        try decodeHistory(value)
    }

    private nonisolated static func decodeHistory(_ stored: StoredValue?) throws -> [UUIDHistoryEntry] {
        guard let value = stored else { return [] }
        guard case .string(let json) = value else { throw CocoaError(.fileReadCorruptFile) }
        return try JSONDecoder().decode([UUIDHistoryEntry].self, from: Data(json.utf8))
    }

    @concurrent private static func encodeHistory(
        _ records: [UUIDHistoryEntry], in snapshot: Store
    ) async throws -> (Store, Data) {
        var next = snapshot
        let data = try JSONEncoder().encode(records)
        next.localStorage["uuidHistory"] = .string(String(decoding: data, as: UTF8.self))
        return (next, try JSONEncoder().encode(next))
    }

    func saveUUIDHistory(_ records: [UUIDHistoryEntry], allowed: () -> Bool) async throws {
        let name = "uuid-generator"
        try await prepareUUID()
        var snapshot = try uuidStore()
        var (next, data) = try await Self.encodeHistory(records, in: snapshot)
        while try uuidStore() != snapshot {
            try Task.checkCancellation()
            let current = try uuidStore()
            guard current.localStorage == snapshot.localStorage else { throw CocoaError(.fileWriteNoPermission) }
            snapshot = current
            (next, data) = try await Self.encodeHistory(records, in: snapshot)
        }
        try Task.checkCancellation()
        guard allowed() else { throw CocoaError(.fileWriteNoPermission) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: fileURL(for: name), options: .atomic)
        stores[name] = next
        dirty.remove(name)
    }
}

extension RaycastExtensionStorage {
    private func speedStore() throws -> Store {
        if let current = stores["speedtest"] { return current }
        let loaded = try Self.readStore(fileURL(for: "speedtest"))
        stores["speedtest"] = loaded
        return loaded
    }

    @concurrent private static func updatedSpeedtest(
        _ snapshot: Store, now: Date, saving: SpeedtestCommand.Result?, deleting: Set<String>
    ) async throws -> (Store, Data?, [SpeedtestCommand.Result]) {
        let limits = snapshot.preferences
        let history = try SpeedtestHistory(
            values: snapshot.localStorage.compactMapValues { $0.jsonValue as? String },
            size: limits["historySize"]?.jsonValue as? String,
            custom: limits["historyCustomSize"]?.jsonValue as? String,
            days: limits["historyRetentionDays"]?.jsonValue as? String,
            now: now, saving: saving, deleting: deleting)
        var next = snapshot
        if let (key, value) = history.addition { next.localStorage[key] = .string(value) }
        for key in history.removed { next.localStorage[key] = nil }
        return (next, next == snapshot ? nil : try JSONEncoder().encode(next), history.rows)
    }

    func clearSpeedtestHistory() throws {
        var current = try speedStore()
        current.localStorage = current.localStorage.filter { !$0.key.hasPrefix(SpeedtestHistory.prefix) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(current).write(to: fileURL(for: "speedtest"), options: .atomic)
        stores["speedtest"] = current
        dirty.remove("speedtest")
    }

    func speedtestHistory(now: Date, saving: SpeedtestCommand.Result? = nil, deleting: Set<String> = [],
                          allowed: () -> Bool) async throws -> [SpeedtestCommand.Result] {
        let file = fileURL(for: "speedtest")
        if stores["speedtest"] == nil {
            let loaded = try await Self.loadSpeedtest(file)
            if stores["speedtest"] == nil { stores["speedtest"] = loaded }
        }
        while true {
            try Task.checkCancellation()
            let snapshot = try speedStore()
            let (next, data, rows) = try await Self.updatedSpeedtest(snapshot, now: now, saving: saving, deleting: deleting)
            try Task.checkCancellation()
            guard allowed() else { throw CancellationError() }
            guard stores["speedtest"] == snapshot else { continue }
            if let data {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
                stores["speedtest"] = next
                dirty.remove("speedtest")
            }
            return rows
        }
    }

    @concurrent private static func loadSpeedtest(_ file: URL) async throws -> Store {
        try readStore(file)
    }
}
