import CalculatorEngine
import Foundation

@MainActor
@Observable
final class CurrencyRateStore {
    enum Status: Equatable {
        case checkingCache
        case loading
        case updated(Date)
        case saved(Date)
        case unavailable

        var isPending: Bool { self == .checkingCache || self == .loading }
    }

    private struct Cache: Codable, Sendable {
        var table: CurrencyRates?
        var fetchedAt: Date?
        var retryAt: Date?

        private static let lifetime: TimeInterval = 24 * 3600
        private static let offlineDelay: TimeInterval = 60
        private static let retryDelay: TimeInterval = 30 * 60

        func isFresh(at now: Date) -> Bool {
            guard table != nil, let fetchedAt else { return false }
            return (0..<Self.lifetime).contains(now.timeIntervalSince(fetchedAt))
        }

        func isCoolingDown(at now: Date) -> Bool {
            guard let retryAt else { return false }
            let remaining = retryAt.timeIntervalSince(now)
            return remaining > 0 && remaining <= Self.retryDelay
        }

        mutating func recordFailure(_ error: any Error, at now: Date) {
            let offline = (error as? URLError)?.code == .notConnectedToInternet
            retryAt = now.addingTimeInterval(offline ? Self.offlineDelay : Self.retryDelay)
        }
    }

    /// The same daily file from two hosts, in the order they are tried.
    static let sources = [
        "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json",
        "https://latest.currency-api.pages.dev/v1/currencies/usd.min.json"
    ].map { URL(string: $0)! }

    private let fileURL: URL
    private let now: @MainActor () -> Date
    private let wait: @MainActor (Duration) async throws -> Void
    private let fetch: @MainActor (URL) async throws -> Data
    private var cache: Cache?
    private var download: Task<Void, Never>?
    @ObservationIgnored private var reading: Task<Void, Never>?

    init(
        fileURL: URL = AppPaths.caches().appendingPathComponent("currency-rates.json"),
        now: @escaping @MainActor () -> Date = Date.init,
        wait: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        fetch: @escaping @MainActor (URL) async throws -> Data = CurrencyRateStore.body
    ) {
        self.fileURL = fileURL
        self.now = now
        self.wait = wait
        self.fetch = fetch
    }

    isolated deinit {
        reading?.cancel()
    }

    /// Nil while a newer table is due, so an expired rate is never copied by accident.
    var rates: CurrencyRates? {
        isPending(at: now()) ? nil : cache?.table
    }

    var status: Status {
        guard let cache else { return .checkingCache }
        let date = now()
        if isPending(at: date) { return .loading }
        guard let table = cache.table else { return .unavailable }
        return cache.isFresh(at: date) ? .updated(table.date) : .saved(table.date)
    }

    var isRefreshing: Bool { download != nil }

    private func isPending(at date: Date) -> Bool {
        guard let cache else { return true }
        if cache.isFresh(at: date) { return false }
        return download != nil || !cache.isCoolingDown(at: date)
    }

    func prepareCache() {
        guard cache == nil, reading == nil else { return }
        reading = Task { [weak self, fileURL] in
            let cache = await Self.read(fileURL)
            guard let self, !Task.isCancelled else { return }
            self.cache = cache
            self.reading = nil
        }
    }

    func refresh(force: Bool = false) async {
        guard !Task.isCancelled else { return }
        prepareCache()
        await reading?.value
        if !force {
            guard !Task.isCancelled, status == .loading else { return }
            do { try await wait(.milliseconds(200)) } catch { return }
        }
        guard !Task.isCancelled, force || isPending(at: now()) else { return }
        if download == nil { download = Task { [weak self] in await self?.load() } }
        await download?.value
    }

    private func load() async {
        defer { download = nil }
        for source in Self.sources {
            do {
                let table = try await Self.decode(fetch(source))
                cache = Cache(table: table, fetchedAt: now())
                break
            } catch {
                cache?.recordFailure(error, at: now())
            }
        }
        if let cache { await Self.write(cache, to: fileURL) }
    }

    @concurrent private static func read(_ fileURL: URL) async -> Cache {
        guard let data = try? Data(contentsOf: fileURL) else { return Cache() }
        let decoder = JSONDecoder()
        if let cache = try? decoder.decode(Cache.self, from: data), cache.table != nil || cache.retryAt != nil {
            return cache
        }
        // No download time, so the first conversion replaces it and it only answers if that fails.
        return Cache(table: (try? decoder.decode(OldFile.self, from: data))?.table)
    }

    /// The file from before the source changed. docs/migrations.md
    private struct OldFile: Decodable {
        private struct Snapshot: Decodable {
            let rates: [String: Double]
            let fetchedAt: Date
        }

        private struct Entry: Decodable {
            let snapshot: Snapshot?
        }

        let table: CurrencyRates?

        init(from decoder: any Decoder) throws {
            let snapshots =
                if let combined = try? Snapshot(from: decoder) {
                    [combined]
                } else {
                    try [String: Entry](from: decoder).values.compactMap(\.snapshot)
                }
            table = snapshots.map(\.fetchedAt).min().map { oldest in
                CurrencyRates(
                    perDollar: snapshots.reduce(into: [:]) { $0.merge($1.rates) { first, _ in first } },
                    date: oldest)
            }
        }
    }

    @concurrent private static func write(_ cache: Cache, to fileURL: URL) async {
        guard let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    @concurrent private static func decode(_ data: Data) async throws -> CurrencyRates {
        try CurrencyRates(feed: data)
    }

    private nonisolated static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    @concurrent private static func body(_ source: URL) async throws -> Data {
        let request = URLRequest(url: source, timeoutInterval: 5)
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
