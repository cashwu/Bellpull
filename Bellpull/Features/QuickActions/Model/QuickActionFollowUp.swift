import Foundation

/// A result carried into chat, where a follow-up needs the text it came from.
enum QuickActionFollowUp {
    static func question(for action: QuickAction, selection: String) -> String {
        var parts = [action.title]
        // The name alone says little about what the reader's own action was told to do.
        if case .custom(let custom) = action { parts.append(custom.instructions) }
        parts.append(String(localized: "Original text:") + "\n" + selection)
        return parts.joined(separator: "\n\n")
    }
}
