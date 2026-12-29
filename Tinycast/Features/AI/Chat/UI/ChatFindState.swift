import Foundation
import Observation

@MainActor
@Observable
final class ChatFindState {
    var query = "" {
        didSet {
            guard query != oldValue else { return }
            current = 0
            carriedInto = nil
        }
    }
    private(set) var current = 0
    /// The chat whose search came from the chat list; nil once the reader types their own.
    private var carriedInto: UUID?
    private var openings = 0
    /// Per message, so a streaming flush searches only the reply that changed.
    @ObservationIgnored private var cache: [UUID: Cached] = [:]

    private typealias Cached = (needle: String, message: ChatMessage, found: [ChatFindOccurrence])

    var needle: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isSearching: Bool { !needle.isEmpty }

    /// Finds what the chat list was filtered by in the chat opened from it.
    func carry(_ query: String, into session: ChatSession) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // A blank filter lists every chat, so it searched for nothing and leaves the reader's find be.
        guard !query.isEmpty else { return }
        self.query = query
        let start = firstSaid(in: session.messages)
        // Found by its title, or by words the transcript draws otherwise: there is nowhere to go.
        if start == nil { self.query = "" }
        current = start ?? 0
        carriedInto = start == nil ? nil : session.id
        openings += 1
    }

    /// The first match in a question or a reply: find marks thinking too, but the list never read it.
    func firstSaid(in messages: [ChatMessage]) -> Int? {
        let replies = Set(messages.filter { $0.role == .assistant }.map(\.id))
        // Thinking is drawn as one text, so its path stops at the segment; a reply's goes on to a block.
        return occurrences(in: messages).firstIndex { $0.leaf.count > 1 || !replies.contains($0.messageID) }
    }

    /// Whether the chat should open at its first match rather than its latest message.
    func opensAtMatch(in id: UUID) -> Bool { carriedInto == id }

    /// The reader never typed a carried search here, so it leaves with the chat it came for.
    func chatChanged(to id: UUID) {
        if let carriedInto, carriedInto != id { query = "" }
    }

    /// Every match, word by word in reading order, not one stop per message.
    func occurrences(in messages: [ChatMessage]) -> [ChatFindOccurrence] {
        let needle = needle
        guard !needle.isEmpty else {
            cache = [:]
            return []
        }
        var next: [UUID: Cached] = [:]
        let found = messages.flatMap { message -> [ChatFindOccurrence] in
            if let hit = cache[message.id], hit.needle == needle, hit.message == message {
                next[message.id] = hit
                return hit.found
            }
            let found = ChatFindIndex.occurrences(of: needle, in: [message])
            next[message.id] = (needle, message, found)
            return found
        }
        cache = next
        return found
    }

    /// Wraps at both ends, as Find does everywhere else on the Mac.
    func step(_ delta: Int, in messages: [ChatMessage]) {
        let count = occurrences(in: messages).count
        guard count > 0 else { return }
        current = ((current + delta) % count + count) % count
    }

    /// What the transcript marks, and where it goes; nil when nothing is looked for.
    func highlight(in session: ChatSession) -> ChatFindHighlight? {
        guard isSearching else { return nil }
        let occurrences = occurrences(in: session.messages)
        return ChatFindHighlight(
            query: needle, matches: Set(occurrences.map(\.messageID)),
            current: currentOccurrence(in: occurrences), opensAtMatch: opensAtMatch(in: session.id),
            opening: openings)
    }

    func currentOccurrence(in occurrences: [ChatFindOccurrence]) -> ChatFindOccurrence? {
        occurrences.isEmpty ? nil : occurrences[min(current, occurrences.count - 1)]
    }
}
