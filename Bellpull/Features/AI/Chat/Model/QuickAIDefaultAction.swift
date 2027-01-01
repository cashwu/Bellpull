import Foundation

/// What ↵ does with Quick AI's finished reply; ⌘↵ always pastes it.
enum QuickAIDefaultAction: String, CaseIterable, Identifiable, Sendable {
    case paste
    case copy
    case continueInChat

    var id: String { rawValue }

    var title: String {
        switch self {
        case .paste: String(localized: "Paste Response")
        case .copy: String(localized: "Copy Response")
        case .continueInChat: String(localized: "Continue in AI Chat")
        }
    }
}
