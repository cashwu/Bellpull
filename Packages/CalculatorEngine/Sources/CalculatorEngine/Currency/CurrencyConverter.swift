import Foundation

struct CurrencyConverter {
    private enum Failure {
        case unavailable
        case unquoted(String, target: Bool)
    }

    private let rates: CurrencyRates?
    private var usesRates = false
    private var failure: Failure?

    init(rates: CurrencyRates?) {
        self.rates = rates
    }

    mutating func convert(_ amount: Double, from: CurrencyDef, to: CurrencyDef) -> Double? {
        let source = from.pricingCode
        let target = to.pricingCode
        if source == target {
            let output = amount * (to.unitsPerCoin / from.unitsPerCoin)
            return output.isFinite ? output : nil
        }

        usesRates = true
        guard let rates else {
            failure = .unavailable
            return nil
        }
        guard let sourceRate = rates.rate(for: source) else {
            failure = .unquoted(source, target: false)
            return nil
        }
        guard let targetRate = rates.rate(for: target) else {
            failure = .unquoted(target, target: true)
            return nil
        }
        let output = amount / (sourceRate * from.unitsPerCoin) * (targetRate * to.unitsPerCoin)
        return output.isFinite ? output : nil
    }

    func result(_ answer: CalcResult?, for query: String) -> CalcResult? {
        let message: String
        switch failure {
        case nil:
            var answer = answer
            answer?.usesRates = usesRates
            return answer
        case .unavailable:
            message = String(
                localized: "Exchange rates unavailable — check your connection.", bundle: .module)
        case .unquoted(let code, let target):
            // Only an implicit regional target can fall back to the amount as typed.
            if target, let answer { return answer }
            message = String(localized: "No exchange rate for \(code).", bundle: .module)
        }
        return CalcResult(expression: query, payload: .error(message: message), usesRates: true)
    }
}

private extension CurrencyDef {
    var pricingCode: String { self == CalcCurrency.satoshi ? "BTC" : code }
    var unitsPerCoin: Double { self == CalcCurrency.satoshi ? CalcCurrency.satoshisPerBitcoin : 1 }
}
