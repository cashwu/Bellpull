import Foundation

/// A chat in Recently Deleted: gone from every list, with its messages still stored.
struct DeletedChat: Identifiable, Equatable, Sendable {
    /// How long a deleted chat can still be restored.
    static let lifetime: TimeInterval = 30 * 86_400

    let conversation: ChatConversation
    let deletedAt: Date

    var id: UUID { conversation.id }

    /// When it goes for good. Retention still counts from the last message, and spares a pinned chat.
    func expiry(keeping retention: AIRetention) -> Date {
        let end = deletedAt + Self.lifetime
        guard !conversation.isPinned, let expiry = retention.expiry(of: conversation.updatedAt)
        else { return end }
        return min(end, expiry)
    }
}
