import Foundation

/// A sent question back in the composer; nothing in the chat changes until it is sent again.
struct ChatEdit: Equatable, Sendable {
    let messageID: UUID
    /// What the composer held before, handed back once the edit is sent or cancelled.
    let draft: String
    let attachments: [ChatAttachment]
}
