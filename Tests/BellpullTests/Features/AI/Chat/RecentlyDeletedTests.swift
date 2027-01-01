import Foundation
import Observation
import Testing

@testable import Bellpull

extension AISuite {
    /// Deleted chats that can still come back. The example numbers are the design's.
    @MainActor
    @Suite("Recently deleted chats", .timeLimit(.minutes(1)))
    struct RecentlyDeletedTests {
        private typealias ChatScratch = AIChatTests.ChatScratch
        private static let now = Date(timeIntervalSince1970: 1_800_000_000)
        private static let day: TimeInterval = 86_400
        private static let picture = AIImage(data: Data([0x89, 0x50]), mimeType: "image/png")

        @Test("E1: a deleted chat leaves the list, the search and its link, and keeps its messages")
        func deletingKeepsTheMessages() throws {
            let scratch = try ChatScratch()
            let kept = scratch.saved("comet tails", at: Self.now)
            let gone = scratch.saved("comet orbits", at: Self.now - 1)
            scratch.store.delete(id: gone, at: Self.now)
            let reopened = scratch.reopened()
            reopened.load(at: Self.now)
            for store in [scratch.store, reopened] {
                #expect(store.conversations.map(\.id) == [kept])
                #expect(store.search("comet").map(\.id) == [kept])
                #expect(store.session(id: gone) == nil)
                #expect(store.deletedChats.map(\.id) == [gone])
                #expect(store.deletedChats.first?.deletedAt == Self.now)
            }
            #expect(try scratch.scalar("SELECT COUNT(*) FROM messages") == 4)
        }

        @Test("E1: the latest deleted comes first, and an unknown chat adds nothing")
        func theLatestDeletedLeads() throws {
            let scratch = try ChatScratch()
            let first = scratch.saved("first", at: Self.now)
            let second = scratch.saved("second", at: Self.now - 1)
            scratch.store.delete(id: first, at: Self.now)
            scratch.store.delete(id: second, at: Self.now + 1)
            scratch.store.delete(id: UUID(), at: Self.now + 2)
            #expect(scratch.store.deletedChats.map(\.id) == [second, first])
            let reopened = scratch.reopened()
            reopened.load(at: Self.now)
            #expect(reopened.deletedChats.map(\.id) == [second, first])
        }

        @Test("E2: a restored chat is back in its place with everything it had")
        func restoringBringsEverythingBack() throws {
            let scratch = try ChatScratch()
            let newer = scratch.saved("newer", at: Self.now)
            var session = ChatSession(createdAt: Self.now - 10)
            session.append(
                ChatMessage(role: .user, text: "Look", sentAt: Self.now - 10, images: [Self.picture]))
            session.append(ChatMessage(role: .assistant, text: "Seen", sentAt: Self.now - 9))
            session.preset = ChatPreset(name: "SEO", instructions: "Review.").stamp
            session.model = .claude(model: "opus", effort: nil)
            scratch.store.save(session)
            let older = scratch.saved("older", at: Self.now - 20)
            scratch.store.rename(id: session.id, to: "Trip")
            scratch.store.setPinned(true, id: session.id)
            let before = try #require(scratch.store.conversation(id: session.id))

            scratch.store.delete(id: session.id, at: Self.now)
            #expect(scratch.store.conversations.map(\.id) == [newer, older])
            let reopened = scratch.reopened()
            reopened.load(at: Self.now)
            reopened.restore(id: session.id)
            #expect(reopened.conversations.map(\.id) == [newer, session.id, older])
            #expect(reopened.conversation(id: session.id) == before)
            #expect(reopened.deletedChats.isEmpty)
            let restored = try #require(reopened.session(id: session.id))
            #expect(restored.messages.map(\.text) == ["Look", "Seen"])
            #expect(restored.messages.first?.images == [Self.picture])
            #expect(restored.preset == session.preset)
            #expect(restored.model == session.model)
            let again = scratch.reopened()
            again.load(at: Self.now)
            #expect(again.conversations.map(\.id) == [newer, session.id, older])
        }

        @Test("E3: deleting all spares the pinned chat and keeps an earlier deletion's time")
        func deletingAllMovesTheRest() throws {
            let scratch = try ChatScratch()
            let pinned = scratch.saved("pinned", at: Self.now)
            let rest = scratch.saved("rest", at: Self.now)
            let earlier = scratch.saved("earlier", at: Self.now)
            scratch.store.setPinned(true, id: pinned)
            scratch.store.delete(id: earlier, at: Self.now - Self.day)
            scratch.store.deleteAll(at: Self.now)
            #expect(scratch.store.conversations.map(\.id) == [pinned])
            #expect(scratch.store.deletedChats.map(\.id) == [rest, earlier])
            #expect(scratch.store.deletedChats.map(\.deletedAt) == [Self.now, Self.now - Self.day])
        }

        @Test("E4: erasing removes the content of deleted chats only")
        func erasingRemovesTheContent() throws {
            let scratch = try ChatScratch()
            let kept = scratch.saved("kept", at: Self.now)
            let one = scratch.saved("one", at: Self.now, images: [Self.picture])
            let two = scratch.saved("two", at: Self.now, images: [Self.picture])
            scratch.store.delete(id: one, at: Self.now)
            scratch.store.delete(id: two, at: Self.now)

            scratch.store.erase(id: kept)
            #expect(scratch.store.session(id: kept) != nil)
            scratch.store.erase(id: one)
            #expect(scratch.store.deletedChats.map(\.id) == [two])
            #expect(try scratch.scalar("SELECT COUNT(*) FROM messages") == 4)
            #expect(try scratch.scalar("SELECT COUNT(*) FROM message_images") == 1)
            scratch.store.eraseAllDeleted()
            #expect(scratch.store.deletedChats.isEmpty)
            #expect(try scratch.scalar("SELECT COUNT(*) FROM messages") == 2)
            #expect(try scratch.scalar("SELECT COUNT(*) FROM message_images") == 0)
            #expect(scratch.store.conversations.map(\.id) == [kept])
        }

        @Test("E5: a deleted chat goes for good after 30 days, pinned or not")
        func thirtyDaysThenGone() throws {
            let scratch = try ChatScratch()
            let plain = scratch.saved("plain", at: Self.now)
            let pinned = scratch.saved("pinned", at: Self.now)
            let kept = scratch.saved("kept", at: Self.now)
            scratch.store.setPinned(true, id: pinned)
            scratch.store.delete(id: plain, at: Self.now)
            scratch.store.delete(id: pinned, at: Self.now)
            scratch.store.purgeDeleted(at: Self.now + 30 * Self.day - 1)
            #expect(Set(scratch.store.deletedChats.map(\.id)) == [plain, pinned])
            scratch.store.purgeDeleted(at: Self.now + 30 * Self.day + 1)
            #expect(scratch.store.deletedChats.isEmpty)
            #expect(scratch.store.conversations.map(\.id) == [kept])
            #expect(try scratch.scalar("SELECT COUNT(*) FROM messages") == 2)
        }

        @Test("E5: loading the history clears what expired meanwhile")
        func loadingClearsTheExpired() throws {
            let scratch = try ChatScratch()
            let old = scratch.saved("old", at: Self.now)
            let new = scratch.saved("new", at: Self.now)
            scratch.store.delete(id: old, at: Self.now)
            scratch.store.delete(id: new, at: Self.now + 5 * Self.day)
            let reopened = scratch.reopened()
            reopened.load(at: Self.now + 31 * Self.day)
            #expect(reopened.deletedChats.map(\.id) == [new])
            #expect(try scratch.scalar("SELECT COUNT(*) FROM messages") == 2)
        }

        /// Rewriting the file takes over a second in a large history, and this runs on a click.
        @Test("R5: clearing expired chats leaves the file to be reused instead of rewriting it")
        func clearingExpiredChatsDoesNotRewriteTheFile() throws {
            let scratch = try ChatScratch()
            let large = AIImage(data: Data(count: 200_000), mimeType: "image/png")
            let id = scratch.saved("old", at: Self.now, images: [large])
            scratch.store.delete(id: id, at: Self.now)
            scratch.store.purgeDeleted(at: Self.now + 31 * Self.day)
            #expect(scratch.store.deletedChats.isEmpty)
            #expect(try scratch.scalar("PRAGMA freelist_count") > 0)
        }

        @Test("E5: deleting another chat, or all of them, clears the ones past 30 days", arguments: [false, true])
        func deletingClearsTheExpired(all: Bool) throws {
            let scratch = try ChatScratch()
            let old = scratch.saved("old", at: Self.now)
            let new = scratch.saved("new", at: Self.now)
            scratch.store.delete(id: old, at: Self.now)
            let later = Self.now + 31 * Self.day
            if all { scratch.store.deleteAll(at: later) } else { scratch.store.delete(id: new, at: later) }
            #expect(scratch.store.deletedChats.map(\.id) == [new])
        }

        @Test("E6: retention also erases a deleted chat past its cutoff, and spares a pinned one")
        func retentionReachesDeletedChats() throws {
            let scratch = try ChatScratch()
            let old = scratch.saved("old", at: Self.now - 8 * Self.day)
            let pinned = scratch.saved("pinned", at: Self.now - 8 * Self.day)
            let fresh = scratch.saved("fresh", at: Self.now)
            scratch.store.setPinned(true, id: pinned)
            for id in [old, pinned, fresh] { scratch.store.delete(id: id, at: Self.now) }
            let cutoff = try #require(AIRetention.week.cutoff(from: Self.now))
            #expect(scratch.store.prune(before: cutoff) == 1)
            #expect(Set(scratch.store.deletedChats.map(\.id)) == [pinned, fresh])
            #expect(try scratch.scalar("SELECT COUNT(*) FROM messages") == 4)
        }

        @Test(
            "E7: the date shown is the earlier of 30 days and retention",
            arguments: [
                (AIRetention.forever, false, 30.0), (.month, false, 20), (.month, true, 30),
                (.threeMonths, false, 30)
            ])
        func theDateShown(retention: AIRetention, pinned: Bool, days: Double) throws {
            let scratch = try ChatScratch()
            let id = scratch.saved("chat", at: Self.now - 10 * Self.day)
            scratch.store.setPinned(pinned, id: id)
            scratch.store.delete(id: id, at: Self.now)
            let deleted = try #require(scratch.store.deletedChats.first)
            #expect(deleted.expiry(keeping: retention) == Self.now + days * Self.day)
        }

        @Test("E8: saving a deleted chat brings it back with its name and pin")
        func savingBringsItBack() throws {
            let scratch = try ChatScratch()
            let id = scratch.saved("chat", at: Self.now)
            scratch.store.rename(id: id, to: "Trip")
            scratch.store.setPinned(true, id: id)
            let session = try #require(scratch.store.session(id: id))
            scratch.store.delete(id: id, at: Self.now)
            scratch.store.save(session)
            let reopened = scratch.reopened()
            reopened.load(at: Self.now)
            for store in [scratch.store, reopened] {
                #expect(store.deletedChats.isEmpty)
                #expect(store.conversation(id: id)?.displayTitle == "Trip")
                #expect(store.conversation(id: id)?.isPinned == true)
            }
        }

        @Test("E9: a chat deleted mid-reply stops, and comes back with what had arrived")
        func aChatDeletedMidReply() async throws {
            let scratch = try ChatScratch()
            let chats = AIChatSurfacesState(history: scratch.store)
            let chat = chats.window
            chat.send("Question", using: HangingProvider())
            let id = chat.session.id
            for await text in Observations({ chat.session.messages.last?.text }) where text == "Partial" {
                break
            }
            chats.delete(id: id)
            #expect(!chat.isStreaming)
            #expect(scratch.store.conversation(id: id) == nil)
            #expect(scratch.store.deletedChats.map(\.id) == [id])
            scratch.store.restore(id: id)
            #expect(chats.openInWindow(id: id))
            #expect(chats.window.session.messages.map(\.role) == [.user, .assistant])
            #expect(chats.window.session.messages.last?.text.hasPrefix("Partial") == true)
        }

        @Test("R5: turning AI off drops the list and leaves the file alone")
        func closingForgetsTheList() throws {
            let scratch = try ChatScratch()
            let id = scratch.saved("chat", at: Self.now)
            scratch.store.delete(id: id, at: Self.now)
            scratch.store.close()
            #expect(scratch.store.deletedChats.isEmpty)
            scratch.store.load(at: Self.now)
            #expect(scratch.store.deletedChats.map(\.id) == [id])
        }

        @Test("R5: a deletion confirmed after AI went off leaves the closed file alone")
        func aClosedHistoryStaysClosed() throws {
            let scratch = try ChatScratch()
            let kept = scratch.saved("kept", at: Self.now)
            let gone = scratch.saved("gone", at: Self.now)
            scratch.store.delete(id: gone, at: Self.now)
            scratch.store.close()
            scratch.store.delete(id: kept, at: Self.now)
            scratch.store.deleteAll(at: Self.now)
            scratch.store.restore(id: gone)
            scratch.store.erase(id: gone)
            scratch.store.eraseAllDeleted()
            scratch.store.purgeDeleted(at: Self.now + 31 * Self.day)
            #expect(scratch.store.conversations.isEmpty)
            #expect(scratch.store.deletedChats.isEmpty)
            #expect(try scratch.scalar("SELECT COUNT(*) FROM messages") == 4)
            #expect(try scratch.scalar("SELECT COUNT(*) FROM conversation_deletions") == 1)
        }

        /// Answers with one word and never finishes.
        private struct HangingProvider: AIProvider {
            func stream(_ request: AIRequest) -> AIProviderStream {
                AIProviderStream { $0.yield(.text("Partial")) }
            }
        }
    }
}
