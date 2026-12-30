import Foundation
import Testing

@testable import CalculatorEngine

/// E numbers refer to docs/superpowers/specs/2026-12-30-calculator-unix-dbm.md.
@Suite("dBm conversions")
struct SignalPowerTests {
    @Test(
        arguments: [
            // E8
            .display("30 dBm in watts", "1 W"),
            .copy("30 dBm in watts", "1 W"),
            .display("0 dbm to mW", "1 mW"),
            .display("-30 dBm to µW", "1 µW"),
            .display("-70 dBm to mW", "1e-07 mW"),
            .display("30dBm -> W", "1 W"),
            .display("what is 30 dBm in watts?", "1 W"),
            .badges("30 dBm in watts", source: "Decibel-Milliwatts", target: "Watts"),
            .expression("30 dBm in watts", "30 dBm in watts"),
            // E9
            .display("100 mW to dBm", "20 dBm"),
            .copy("100 mW to dBm", "20 dBm"),
            .display("1 W to dBm", "30 dBm"),
            .display("1 mW to dBm", "0 dBm"),
            .display("0.7 mW + 0.2 mW + 0.1 mW to dBm", "0 dBm"),
            .display("2 W to dBm", "33.01029996 dBm"),
            .display("1 W + 1 W to dBm", "33.01029996 dBm"),
            .badges("100 mW to dBm", source: "Milliwatts", target: "Decibel-Milliwatts")
        ] as [CalcCase])
    func convertsBothWays(_ row: CalcCase) throws {
        #expect(try row.offline.actual() == row.expected)
    }

    /// E11
    @Test func readsTheRegionsDecimalSeparator() throws {
        let row = CalcCase.display("-0,5 dBm to mW", "0,8912509381 mW").localized(.italian)
        #expect(try row.offline.actual() == row.expected)
    }

    /// E10
    @Test(arguments: [
        "30 dBm", "10 + 20 dBm to W", "30 dBm to kg", "1 kg to dBm", "0 W to dBm", "-1 W to dBm", "5 to dBm",
        "99999 dBm to W", "-99999 dBm to W", "dBm to W", "30 dBm to dBm", "30 dBm + 1 W to dBm"
    ])
    func otherTextHasNoCard(_ query: String) throws {
        #expect(try CalcFixtures.evaluate(query) == nil)
    }

    /// A dBm answer typed back is not a value the calculator can continue from; a power is.
    @Test func onlyAPowerChains() throws {
        #expect(try #require(try CalcFixtures.evaluate("30 dBm in watts")).canChain)
        #expect(!(try #require(try CalcFixtures.evaluate("1 W to dBm")).canChain))
    }
}
