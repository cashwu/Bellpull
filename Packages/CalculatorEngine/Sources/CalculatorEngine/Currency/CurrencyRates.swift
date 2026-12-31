import Foundation

/// One day's table: how many units of each currency, coin or metal a US dollar buys.
public struct CurrencyRates: Codable, Equatable, Sendable {
    private let perDollar: [String: Double]
    /// Midnight UTC of the day the source gives the table. Only a table saved before the source
    /// changed has its download time here instead. docs/migrations.md
    public let date: Date

    public init(perDollar: [String: Double], date: Date) {
        self.perDollar = perDollar
        self.date = date
    }

    private struct Feed: Decodable {
        let date: String
        let usd: [String: Double]
    }

    /// Reads the daily file, which keys money, coins and metals alike by lowercase code.
    public init(feed data: Data) throws {
        let feed = try JSONDecoder().decode(Feed.self, from: data)
        date = try Date(feed.date, strategy: .iso8601.year().month().day())
        perDollar = Dictionary(
            feed.usd.lazy.filter { $0.value > 0 && $0.value.isFinite }.map { ($0.key.uppercased(), $0.value) },
            uniquingKeysWith: { first, _ in first })
        // An error page's table, or one with only the dollar itself, prices nothing.
        guard perDollar.contains(where: { $0.key != "USD" }) else { throw URLError(.cannotParseResponse) }
    }

    func rate(for code: String) -> Double? {
        if code == "USD" { return 1 }
        guard let rate = perDollar[code], rate > 0, rate.isFinite else { return nil }
        return rate
    }
}
