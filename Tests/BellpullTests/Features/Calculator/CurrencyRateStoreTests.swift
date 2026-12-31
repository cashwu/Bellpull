import CalculatorEngine
import Foundation
import Observation
import Testing

@testable import Bellpull

@Suite("Exchange rates")
@MainActor
struct CurrencyRateStoreTests {
    private static func feed(_ date: String = "2026-12-31", eur: Double = 0.9) -> Data {
        Data(#"{"date":"\#(date)","usd":{"usd":1,"eur":\#(eur),"btc":0.00005}}"#.utf8)
    }

    private static let day = Date(timeIntervalSince1970: 1_798_675_200)  // 2026-12-31 UTC
    private static let primary = CurrencyRateStore.sources[0]
    private static let backup = CurrencyRateStore.sources[1]

    @MainActor
    private final class Fixture {
        let directory: ScratchDirectory
        var fileURL: URL { directory.url.appending(path: "currency-rates.json") }
        var date = day.addingTimeInterval(36_000)
        var calls: [URL] = []
        var responses: [URL: Data] = [primary: feed(), backup: feed()]
        var failures: [URL: URLError.Code] = [:]
        var network: ControlledWaits?

        init() throws {
            directory = try ScratchDirectory()
        }

        func fail(_ code: URLError.Code) { failures = [primary: code, backup: code] }

        func makeStore(
            wait: @escaping @MainActor (Duration) async throws -> Void = { _ in }
        ) -> CurrencyRateStore {
            CurrencyRateStore(fileURL: fileURL, now: { self.date }, wait: wait) { source in
                self.calls.append(source)
                try await self.network?.suspend(for: .zero)
                if let code = self.failures[source] { throw URLError(code) }
                guard let data = self.responses[source] else { throw URLError(.badServerResponse) }
                return data
            }
        }
    }

    private let fixture: Fixture

    init() throws {
        fixture = try Fixture()
    }

    private func answer(_ query: String, _ store: CurrencyRateStore) throws -> CalcResult {
        try #require(CalcMemo.evaluate(query, rates: store.rates, format: .english))
    }

    @Test func ordinaryCalculationsNeedNoRates() throws {
        let store = fixture.makeStore()
        for query in ["2+2", "$10 + $5", "10 pounds to kg", "1 btc to sats"] {
            let result = try answer(query, store)
            #expect(result.isActionable)
            #expect(!result.usesRates)
        }
        #expect(fixture.calls.isEmpty)
    }

    @Test func oneDownloadPricesMoneyAndCoins() async throws {
        let store = fixture.makeStore()
        await store.refresh()
        #expect(try answer("10 usd to eur", store).payload == .value(display: "9.00 EUR", copyText: "9.00 EUR"))
        #expect(
            try answer("1 btc to eur", store).payload
                == .value(display: "18,000.00 EUR", copyText: "18000.00 EUR"))
        #expect(fixture.calls == [Self.primary])
    }

    @Test func aFreshTableSurvivesRelaunchAndOnlyAnExpiredTableRefreshes() async {
        let store = fixture.makeStore()
        let original = fixture.date
        await store.refresh()
        #expect(store.status == .updated(Self.day))
        fixture.date = original.addingTimeInterval(24 * 3600 - 1)
        let reopened = fixture.makeStore()
        await reopened.refresh()
        #expect(fixture.calls == [Self.primary])
        #expect(reopened.rates == store.rates)
        #expect(reopened.status == .updated(Self.day))
        fixture.date = original.addingTimeInterval(24 * 3600)
        #expect(reopened.rates == nil)
        fixture.responses[Self.primary] = Self.feed("2027-01-01")
        await reopened.refresh()
        #expect(fixture.calls == [Self.primary, Self.primary])
        #expect(reopened.status == .updated(Self.day.addingTimeInterval(24 * 3600)))
    }

    @Test(.timeLimit(.minutes(1)))
    func preparingTheCacheMakesFreshRatesAvailableBeforeTheFirstQuery() async throws {
        let store = fixture.makeStore()
        await store.refresh()
        let reopened = fixture.makeStore()
        let statuses = Observations { reopened.status }
        reopened.prepareCache()
        for await status in statuses where status != .checkingCache { break }
        try Task.checkCancellation()
        #expect(try answer("10 USD to EUR", reopened).isActionable)
        #expect(fixture.calls == [Self.primary])
    }

    @Test func aQueryDuringTheCacheReadSkipsTheDownloadForFreshRates() async throws {
        let store = fixture.makeStore()
        await store.refresh()
        let reopened = fixture.makeStore { _ in Issue.record("A cache hit should skip the request delay") }
        reopened.prepareCache()
        #expect(try !answer("10 USD to EUR", reopened).isActionable)
        #expect(reopened.status == .checkingCache)
        await reopened.refresh()
        #expect(reopened.status == .updated(Self.day))
        #expect(try answer("10 USD to EUR", reopened).isActionable)
        #expect(fixture.calls == [Self.primary])
    }

    // MARK: Two hosts

    @Test(arguments: [URLError.Code.timedOut, .badServerResponse, .cannotFindHost])
    func theBackupAnswersWhenThePrimaryFails(_ error: URLError.Code) async throws {
        fixture.failures[Self.primary] = error
        fixture.responses[Self.backup] = Self.feed(eur: 0.8)
        let store = fixture.makeStore()
        await store.refresh()
        #expect(fixture.calls == [Self.primary, Self.backup])
        #expect(store.status == .updated(Self.day))
        #expect(try answer("10 usd to eur", store).payload == .value(display: "8.00 EUR", copyText: "8.00 EUR"))
    }

    @Test func aPrimaryThatServesSomethingElseAlsoFallsBack() async {
        fixture.responses[Self.primary] = Data("<html>Sign in</html>".utf8)
        let store = fixture.makeStore()
        await store.refresh()
        #expect(fixture.calls == [Self.primary, Self.backup])
        #expect(store.status == .updated(Self.day))
    }

    @Test(arguments: [
        (URLError.Code.notConnectedToInternet, 60.0), (.timedOut, 1800.0), (.badServerResponse, 1800.0)
    ])
    func twoFailuresStayQuietAcrossRestartsUntilTheNextEligibleQuery(
        _ error: URLError.Code, _ delay: TimeInterval
    ) async throws {
        fixture.fail(error)
        let store = fixture.makeStore()
        await store.refresh()
        #expect(store.status == .unavailable)
        #expect(try !answer("10 usd to eur", store).isActionable)
        #expect(fixture.calls == [Self.primary, Self.backup])
        fixture.failures = [:]
        fixture.calls = []
        fixture.date.addTimeInterval(delay - 1)
        let reopened = fixture.makeStore()
        await reopened.refresh()
        #expect(reopened.status == .unavailable)
        #expect(fixture.calls.isEmpty)
        fixture.date.addTimeInterval(1)
        #expect(reopened.status == .loading)
        await reopened.refresh()
        #expect(fixture.calls == [Self.primary])
        #expect(reopened.status == .updated(Self.day))
    }

    @Test(.timeLimit(.minutes(1)))
    func expiredRatesCannotBeCopiedUntilBothHostsFail() async throws {
        let store = fixture.makeStore()
        let query = "10 usd to eur"
        await store.refresh()
        let original = try answer(query, store)
        #expect(original.isActionable)
        fixture.date.addTimeInterval(24 * 3600)
        fixture.fail(.timedOut)
        let network = ControlledWaits()
        fixture.network = network
        let refresh = Task { await store.refresh() }
        for _ in Self.primaryThenBackup {
            let request = try await network.next()
            #expect(store.status == .loading)
            #expect(try !answer(query, store).isActionable)
            request.release()
        }
        await refresh.value
        #expect(store.status == .saved(Self.day))
        #expect(try answer(query, store) == original)
        let reopened = fixture.makeStore()
        await reopened.refresh()
        #expect(reopened.status == .saved(Self.day))
        #expect(fixture.calls.count == 3)
    }

    private static let primaryThenBackup = [primary, backup]

    // MARK: Requests

    @Test(.timeLimit(.minutes(1)))
    func leavingDuringTheDebounceCancelsTheRequest() async throws {
        let delay = ControlledWaits()
        let store = fixture.makeStore(wait: delay.suspend)
        let refresh = Task { await store.refresh() }
        let wait = try await delay.next()
        #expect(wait.duration == .milliseconds(200))
        refresh.cancel()
        await refresh.value
        #expect(fixture.calls.isEmpty)
        #expect(!store.isRefreshing)
    }

    @Test(.timeLimit(.minutes(1)))
    func overlappingAutomaticAndManualRequestsShareTheSameFetch() async throws {
        let network = ControlledWaits()
        fixture.network = network
        let store = fixture.makeStore()
        let first = Task { await store.refresh() }
        let request = try await network.next()
        let second = Task { await store.refresh(force: true) }
        first.cancel()
        #expect(store.isRefreshing)
        request.release()
        await first.value
        await second.value
        #expect(store.status == .updated(Self.day))
        #expect(!store.isRefreshing)
        #expect(fixture.calls == [Self.primary])
        #expect(try answer("10 usd to eur", store).isActionable)
    }

    @Test func manualRefreshReplacesAFreshQuoteAndReevaluatesTheSameQuery() async throws {
        let store = fixture.makeStore()
        let query = "12 usd to eur"
        await store.refresh()
        #expect(try answer(query, store).payload == .value(display: "10.80 EUR", copyText: "10.80 EUR"))
        // The source can correct a day it has already published.
        fixture.responses[Self.primary] = Self.feed(eur: 0.8)
        await store.refresh(force: true)
        #expect(fixture.calls == [Self.primary, Self.primary])
        #expect(try answer(query, store).payload == .value(display: "9.60 EUR", copyText: "9.60 EUR"))
    }

    // MARK: Files saved before the source changed

    private nonisolated static let saved = Date(timeIntervalSince1970: 1_798_600_000)
    private nonisolated static let oldFiles = {
        let time = saved.timeIntervalSinceReferenceDate
        let fiat = #"{"base":"USD","rates":{"EUR":0.7},"fetchedAt":\#(time + 60)}"#
        let coins = #"{"base":"USD","rates":{"BTC":0.0001},"fetchedAt":\#(time)}"#
        return [
            #"{"base":"USD","rates":{"EUR":0.7,"BTC":0.0001},"fetchedAt":\#(time)}"#,
            #"{"fiat":{"snapshot":\#(fiat)},"crypto":{"snapshot":\#(coins),"retryAt":\#(time)}}"#
        ]
    }()

    @Test(arguments: oldFiles)
    func anOldFileIsReplacedByTheFirstDownload(_ file: String) async throws {
        try Data(file.utf8).write(to: fixture.fileURL)
        fixture.date = Self.saved.addingTimeInterval(3600)
        let store = fixture.makeStore()
        await store.refresh()
        #expect(fixture.calls == [Self.primary])
        #expect(store.status == .updated(Self.day))
        #expect(try answer("10 usd to eur", store).payload == .value(display: "9.00 EUR", copyText: "9.00 EUR"))
    }

    @Test(arguments: oldFiles)
    func anOldFileAnswersWithItsDateWhileBothHostsFail(_ file: String) async throws {
        try Data(file.utf8).write(to: fixture.fileURL)
        fixture.date = Self.saved.addingTimeInterval(3600)
        fixture.fail(.timedOut)
        let store = fixture.makeStore()
        await store.refresh()
        #expect(store.status == .saved(Self.saved))
        #expect(
            try answer("1 btc to eur", store).payload
                == .value(display: "7,000.00 EUR", copyText: "7000.00 EUR"))
    }

    @Test(arguments: ["", "{}", "[]", #"{"fiat":{},"crypto":{"retryAt":1}}"#, #"{"table":{"EUR":1}}"#])
    func anUnreadableFileStartsOver(_ file: String) async throws {
        try Data(file.utf8).write(to: fixture.fileURL)
        let store = fixture.makeStore()
        await store.refresh()
        #expect(fixture.calls == [Self.primary])
        #expect(store.status == .updated(Self.day))
    }
}
