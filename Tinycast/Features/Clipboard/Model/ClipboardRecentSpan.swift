import Foundation

/// How far back Delete Recent Entries reaches, in minutes.
enum ClipboardRecentSpan: Int, CaseIterable, Sendable {
    case fiveMinutes = 5
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case hour = 60
    case day = 1440

    var duration: TimeInterval { TimeInterval(rawValue) * 60 }

    var title: String {
        rawValue < 60
            ? String(localized: "Last \(rawValue) Minutes") : String(localized: "Last \(rawValue / 60) Hours")
    }

    var confirmation: String {
        rawValue < 60
            ? String(
                localized: """
                    Are you sure you want to delete the entries from the last \
                    \(rawValue) minutes? Pinned entries are kept.
                    """)
            : String(
                localized: """
                    Are you sure you want to delete the entries from the last \
                    \(rawValue / 60) hours? Pinned entries are kept.
                    """)
    }
}
