import Foundation

/// Signal level against power, 0 dBm at 1 mW: `30 dBm in watts` is 1 W, `100 mW to dBm` 20 dBm.
/// A logarithmic scale has no factor, so it stays out of the unit catalog, whose arithmetic is linear.
enum CalcSignalPower {
    private static let badge = "Decibel-Milliwatts"
    private static let wattsPerMilliwatt = 0.001

    static func evaluate(_ tokens: [CalcToken], query: String) -> CalcResult? {
        guard tokens.count >= 4, CalcUnits.isConnector(tokens[tokens.count - 2]),
            case .ident(let target) = tokens[tokens.count - 1]
        else { return nil }
        let source = Array(tokens.dropLast(2))
        return isDBm(target)
            ? level(of: source, query: query) : power(of: source, target: target, query: query)
    }

    private static func isDBm(_ name: String) -> Bool { name.lowercased() == "dbm" }

    private static func power(of source: [CalcToken], target: String, query: String) -> CalcResult? {
        guard case .ident(let name) = source.last, isDBm(name),
            let unit = CalcUnits.byName[target], unit.category == .power,
            let level = signedNumber(source.dropLast())
        else { return nil }
        let watts = pow(10, level / 10) * wattsPerMilliwatt
        let amount = watts / unit.factor
        guard amount.isFinite, amount > 0 else { return nil }
        return CalcResult(
            expression: CalcFormatter.expression(query), sourceBadge: badge, targetBadge: unit.name,
            payload: .measurement(amount, unit: unit))
    }

    private static func level(of source: [CalcToken], query: String) -> CalcResult? {
        guard let value = CalcExpressionParser.value(source), case .unit(let unit) = value.kind,
            unit.category == .power
        else { return nil }
        let milliwatts = value.amount * unit.factor / wattsPerMilliwatt
        guard milliwatts.isFinite, milliwatts > 0 else { return nil }
        // Past ten decimals is noise, which would show `0.7 mW + 0.2 mW + 0.1 mW` as -9.6e-16 dBm.
        let level = (10 * log10(milliwatts) * 1e10).rounded() / 1e10
        return CalcResult(
            expression: CalcFormatter.expression(query), sourceBadge: unit.name, targetBadge: badge,
            payload: .number(level, suffix: " dBm"), canChain: false)
    }

    /// One literal with an optional sign: adding levels multiplies powers, so a sum has no plain reading.
    private static func signedNumber(_ tokens: ArraySlice<CalcToken>) -> Double? {
        guard let last = tokens.last, let value = CalcQuantity.numberValue(last) else { return nil }
        switch tokens.dropLast() {
        case []: return value
        case [.op(.subtract)]: return -value
        case [.op(.add)]: return value
        default: return nil
        }
    }
}
