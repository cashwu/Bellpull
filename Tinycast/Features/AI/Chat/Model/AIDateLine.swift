import Foundation

/// Tells a model what day it is, on the routes not known to say so themselves.
enum AIDateLine {
    static func text(for model: AIModelSelection?, at now: Date, in timeZone: TimeZone) -> String? {
        guard let model, !model.needsNoDate else { return nil }
        // Fixed, so a Mac set to another calendar or language still names the day the model expects.
        let day = Date.VerbatimFormatStyle(
            format: """
                \(weekday: .wide), \(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits)
                """,
            locale: Locale(identifier: "en_US_POSIX"), timeZone: timeZone,
            calendar: Calendar(identifier: .gregorian))
        return "Today is \(now.formatted(day)) (\(timeZone.identifier))."
    }
}

extension AIModelSelection {
    /// `claude` and `codex` date their own requests; the on-device model takes no instructions.
    fileprivate var needsNoDate: Bool {
        switch self {
        case .claude, .codex, .appleIntelligence: return true
        case .api, .openCode, .grok, .cursor: return false
        }
    }
}
