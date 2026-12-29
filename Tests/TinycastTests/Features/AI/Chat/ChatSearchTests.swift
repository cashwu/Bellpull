import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Tinycast

extension AISuite {
    /// Finding saved chats by what was said in them. The example numbers are the design's.
    @MainActor
    @Suite("Chat search")
    struct ChatSearchTests {
        private static let start = Date(timeIntervalSince1970: 1_000)

        private static func chat(_ messages: [ChatMessage], at moment: Date = start) -> ChatSession {
            var session = ChatSession(createdAt: moment)
            for message in messages { session.append(message) }
            return session
        }

        private static func message(
            _ role: ChatMessage.Role, _ text: String, at offset: TimeInterval = 0
        ) -> ChatMessage {
            ChatMessage(role: role, text: text, sentAt: start + offset)
        }

        /// The middle of a chat is in neither its title nor its preview.
        private static func buried(_ role: ChatMessage.Role, _ text: String) -> ChatSession {
            let other = message(role == .user ? .assistant : .user, "filler")
            let middle = role == .user ? [other, message(.user, text)] : [message(.assistant, text), other]
            return chat([message(.user, "First question")] + middle + [message(.assistant, "Last reply")])
        }

        // MARK: Finding

        @Test(
            "E1, E2, E3: a chat is found by a question or a reply in its middle",
            arguments: [
                (ChatMessage.Role.user, "Where is the Falcon parked", "falcon"),
                (.assistant, "It is parked in Hangar Nine", "hangar nine"),
                (.assistant, "建議先備份資料庫再升級", "備份資料庫")
            ])
        func foundByItsMessages(role: ChatMessage.Role, text: String, query: String) throws {
            let scratch = try AIChatTests.ChatScratch()
            let session = Self.buried(role, text)
            scratch.store.save(session)
            scratch.saved("unrelated", at: Self.start)
            #expect(scratch.store.search(query).map(\.id) == [session.id])
            #expect(scratch.store.snippet(of: session.id, matching: query)?.contains(text.suffix(5)) == true)
        }

        @Test("E4: thinking, web searches, tool calls and file names are not searched")
        func onlyMessagesAreSearched() throws {
            let scratch = try AIChatTests.ChatScratch()
            let reply = ChatMessage(
                role: .assistant, text: "Done", sentAt: Self.start,
                searches: [ChatSearch(query: "needle", isComplete: true, textOffset: 0, sequence: 0)],
                toolUses: [
                    ChatToolUse(
                        callID: "1", origin: "needle", title: "needle", state: .completed, textOffset: 0,
                        sequence: 1)
                ],
                reasoning: [ChatReasoning(text: "needle", textOffset: 0)])
            let question = ChatMessage(
                role: .user, text: "Look", sentAt: Self.start,
                documents: [AIDocument(data: Data("needle".utf8), mimeType: "text/plain", name: "needle.txt")]
            )
            scratch.store.save(Self.chat([question, reply]))
            #expect(scratch.store.search("needle").isEmpty)
        }

        @Test("E5: a reply's hidden choices never match, while the words it shows do")
        func hiddenChoicesNeverMatch() throws {
            let scratch = try AIChatTests.ChatScratch()
            let session = Self.buried(.assistant, "Pick a fruit\n\n```choices\nMango\nPapaya\n```")
            scratch.store.save(session)
            #expect(scratch.store.search("mango").isEmpty)
            #expect(scratch.store.search("fruit").map(\.id) == [session.id])
            #expect(scratch.store.snippet(of: session.id, matching: "fruit") == "Pick a fruit")
        }

        @Test("E5: the latest reply's hidden choices never match either")
        func hiddenChoicesOfTheLatestReply() throws {
            let scratch = try AIChatTests.ChatScratch()
            scratch.store.save(
                Self.chat([
                    Self.message(.user, "Hi"),
                    Self.message(.assistant, "Pick a fruit\n\n```choices\nMango\n```")
                ]))
            #expect(scratch.store.search("mango").isEmpty)
            #expect(scratch.store.search("fruit").count == 1)
        }

        @Test(
            "E5: what stands around the choices is still found, however they are written",
            arguments: [
                "Fruit\n\n```choices\nMango\n```\n\nAfterwards", "Fruit, Afterwards\n\nchoices\n- Mango",
                "Fruit, Afterwards\n\n```choices\nMango", "```choices\nMango\n```\nFruit, Afterwards"
            ])
        func wordsAroundTheChoices(reply: String) throws {
            let scratch = try AIChatTests.ChatScratch()
            scratch.store.save(Self.chat([Self.message(.user, "Hi"), Self.message(.assistant, reply)]))
            #expect(scratch.store.search("mango").isEmpty)
            #expect(scratch.store.search("choices").isEmpty)
            #expect(scratch.store.search("fruit").count == 1)
            #expect(scratch.store.search("afterwards").count == 1)
        }

        @Test(
            "E5: choices the transcript shows as text are searched as text",
            arguments: [
                "Fruit\r\n```choices mango\r\nPapaya",
                "```text\nplain prose of more than forty bytes, kept open until the end\nchoices\n- Mango"
            ])
        func shownFences(text: String) throws {
            let scratch = try AIChatTests.ChatScratch()
            let reply = Self.message(.assistant, text)
            #expect(ChatChoices.split(reply.text).choices.isEmpty)
            scratch.store.save(Self.chat([Self.message(.user, "Hi"), reply]))
            #expect(scratch.store.search("mango").count == 1)
        }

        @Test("Folding finds what SQLite finds: ASCII letters in either case, everything else as it is")
        func foldingASCII() {
            let text = "Ünï CHOICES 備份 é"
            #expect(text.rangeFoldingASCII(of: "choices").map { String(text[$0]) } == "CHOICES")
            #expect(text.rangeFoldingASCII(of: "備份 é").map { String(text[$0]) } == "備份 é")
            #expect(text.rangeFoldingASCII(of: "É") == nil)
            #expect(text.rangeFoldingASCII(of: text + "!") == nil)
            #expect("".rangeFoldingASCII(of: "a") == nil)
            #expect("aab".rangeFoldingASCII(of: "ab").map { String("aab"[$0]) } == "ab")
        }

        @Test("E5: a later message still matches when an earlier one only hides the words")
        func aHiddenMatchDoesNotMaskALaterOne() throws {
            let scratch = try AIChatTests.ChatScratch()
            let session = Self.chat([
                Self.message(.user, "First question"),
                Self.message(.assistant, "Pick\n\n```choices\nMango\n```"),
                Self.message(.user, "Mango then"), Self.message(.assistant, "Last reply")
            ])
            scratch.store.save(session)
            #expect(scratch.store.snippet(of: session.id, matching: "mango") == "Mango then")
        }

        @Test("E6: % and _ are looked for as typed", arguments: ["100%", "a_b", "it's", #"c:\dir"#])
        func punctuationIsLiteral(query: String) throws {
            let scratch = try AIChatTests.ChatScratch()
            let session = Self.buried(.assistant, "Here \(query) is")
            scratch.store.save(session)
            scratch.store.save(Self.buried(.assistant, "Here 1000 axb its c:/dir is"))
            #expect(scratch.store.search(query).map(\.id) == [session.id])
        }

        @Test("E7: titles and names still match, without a snippet, and results stay newest first")
        func titlesStillMatch() throws {
            let scratch = try AIChatTests.ChatScratch()
            let named = scratch.saved("one", at: Self.start)
            scratch.store.rename(id: named, to: "Zebra")
            let body = Self.chat(
                [Self.message(.user, "two"), Self.message(.user, "a zebra"), Self.message(.assistant, "ok")],
                at: Self.start + 50)
            scratch.store.save(body)
            #expect(scratch.store.search("zebra").map(\.id) == [body.id, named])
            #expect(scratch.store.snippet(of: named, matching: "zebra") == nil)
            #expect(scratch.store.search("  ").count == 2)
            #expect(scratch.store.snippet(of: body.id, matching: "  ") == nil)
        }

        @Test("E8: the same search follows a new message, a sync, a deletion and turning AI off")
        func resultsFollowTheHistory() throws {
            let scratch = try AIChatTests.ChatScratch()
            var session = Self.chat([Self.message(.user, "One"), Self.message(.assistant, "Two")])
            scratch.store.save(session)
            #expect(scratch.store.search("comet").isEmpty)
            session.append(Self.message(.user, "A comet", at: 1))
            session.append(Self.message(.assistant, "Yes", at: 2))
            session.append(Self.message(.user, "Bye", at: 3))
            scratch.store.save(session)
            #expect(scratch.store.search("comet").map(\.id) == [session.id])
            let synced = Self.chat([Self.message(.user, "Hi"), Self.message(.user, "A comet", at: 1)])
            #expect(
                scratch.store.applySynced(
                    ChatSyncPayload(session: synced, conversation: synced.summary)))
            #expect(scratch.store.search("comet").count == 2)
            scratch.store.remove(id: synced.id)
            scratch.store.remove(id: session.id)
            #expect(scratch.store.search("comet").isEmpty)

            scratch.store.save(session)
            #expect(scratch.store.search("comet").count == 1)
            scratch.store.close()
            #expect(scratch.store.search("comet").isEmpty)
        }

        @Test("E8: searching with AI off never creates the history file")
        func searchingWhileOffTouchesNothing() throws {
            let scratch = try AIChatTests.ChatScratch()
            #expect(scratch.store.search("comet").isEmpty)
            #expect(!FileManager.default.fileExists(atPath: scratch.database.path))
        }

        // MARK: Snippets

        @Test("E9: a snippet is one line that starts shortly before the match")
        func snippetsAreShort() {
            #expect(
                ChatSearchSnippet.make(
                    lead: "Some words that come before the ", rest: "match\n\nand  after", isCut: false)
                    == "…before the match and after")
            #expect(ChatSearchSnippet.make(lead: "Hi ", rest: "match", isCut: false) == "Hi match")
            #expect(ChatSearchSnippet.make(lead: "Hi ", rest: "match", isCut: true) == "…Hi match")
            #expect(
                ChatSearchSnippet.make(lead: "一二三四五六七八九十甲乙丙丁", rest: "符合", isCut: false)
                    == "…三四五六七八九十甲乙丙丁符合")
            let long = String(repeating: "a", count: 500)
            #expect(
                ChatSearchSnippet.make(lead: "", rest: long, isCut: false).count == ChatSearchSnippet.limit)
        }

        @Test("E9: the match deep in a long reply is in its snippet")
        func deepMatches() throws {
            let scratch = try AIChatTests.ChatScratch()
            let filler = String(repeating: "字詞 word 🙂 ", count: 400)
            let session = Self.buried(.assistant, filler + "the NEEDLE here")
            scratch.store.save(session)
            #expect(scratch.store.snippet(of: session.id, matching: "needle") == "…word 🙂 the NEEDLE here")
        }

        // MARK: Finding again in the opened chat

        @Test("E10: a chat opened from a search is found in, at its first match")
        func carriesTheSearch() {
            let session = Self.buried(.assistant, "A comet and a comet")
            let find = ChatFindState()
            find.carry(" comet ", into: session)
            #expect(find.needle == "comet")
            #expect(find.opensAtMatch(in: session.id))
            #expect(find.currentOccurrence(in: find.occurrences(in: session.messages))?.index == 0)
            find.step(1, in: session.messages)
            find.carry("comet", into: session)
            #expect(find.current == 0)
        }

        @Test("E10: thinking is marked too, but the chat opens at the words that were said")
        func skipsThinking() {
            var reply = Self.message(.assistant, "A comet")
            reply.reasoning = [ChatReasoning(text: "comet, comet", textOffset: 0)]
            var other = Self.message(.assistant, "Nothing")
            other.reasoning = [ChatReasoning(text: "comet", textOffset: 0)]
            let find = ChatFindState()
            let said = Self.chat([Self.message(.user, "Hi"), reply])
            find.carry("comet", into: said)
            #expect(find.occurrences(in: said.messages).count == 3)
            #expect(find.current == 2)
            find.carry("comet", into: Self.chat([Self.message(.user, "Hi"), other]))
            #expect(!find.isSearching)
        }

        @Test("E11: a chat found only by its title opens without a search, dropping the last one")
        func nothingToCarry() {
            let find = ChatFindState()
            find.query = "old"
            find.carry("comet", into: Self.buried(.assistant, "nothing"))
            #expect(!find.isSearching)
        }

        @Test("E12: a carried search ends with its chat, while a typed one stays")
        func carriedSearchesEnd() {
            let session = Self.buried(.assistant, "A comet")
            let find = ChatFindState()
            find.carry("comet", into: session)
            find.chatChanged(to: session.id)
            #expect(find.isSearching)
            find.chatChanged(to: UUID())
            #expect(!find.isSearching)

            find.carry("comet", into: session)
            find.carry("  ", into: Self.buried(.assistant, "Else"))
            #expect(find.needle == "comet")
            find.query = "come"
            #expect(!find.opensAtMatch(in: session.id))
            find.chatChanged(to: UUID())
            #expect(find.needle == "come")
        }

        @Test(
            "E10, E13: a transcript opens at the match, and at its end without a search",
            arguments: [true, false])
        func opensAtTheMatch(searching: Bool) async throws {
            let filler = String(repeating: "Some filler words to wrap over lines. ", count: 30)
            let session = Self.chat(
                [Self.message(.user, "Start"), Self.message(.assistant, "\(filler)\n\nA comet.\n\n\(filler)")]
                    + (0..<6).map { Self.message($0 % 2 == 0 ? .user : .assistant, filler) })
            let find = ChatFindState()
            find.carry("comet", into: session)
            let occurrences = find.occurrences(in: session.messages)
            let highlight = ChatFindHighlight(
                query: "comet", matches: Set(occurrences.map(\.messageID)),
                current: find.currentOccurrence(in: occurrences), opensAtMatch: true)
            let mounted = MountedView(
                ChatTranscriptView(
                    messages: session.messages, status: nil, usage: nil, surface: .window,
                    find: searching ? highlight : nil
                ), height: 400)
            let scroll = try #require(mounted.views(ofType: NSScrollView.self).first)
            let reply = try #require(mounted.views(ofType: ChatSelectableTextView.self).first)
            for _ in 0..<100 {
                try await Task.sleep(for: .milliseconds(10))
                mounted.render()
            }
            let end = (scroll.documentView?.frame.height ?? 0) - scroll.contentView.bounds.height
            let offset = scroll.contentView.bounds.minY
            #expect(end > 1_000)
            if searching {
                // The reply is far taller than the window, so only its middle shows the words.
                let match = (reply.string as NSString).range(of: "comet")
                let layout = try #require(reply.layoutManager)
                let container = try #require(reply.textContainer)
                let glyphs = layout.glyphRange(forCharacterRange: match, actualCharacterRange: nil)
                let drawn = layout.boundingRect(forGlyphRange: glyphs, in: container)
                let place = reply.convert(drawn, to: scroll.contentView)
                #expect(abs(place.midY - scroll.contentView.bounds.midY) < 30)
            } else {
                #expect(abs(offset - end) < 40)
            }
        }
    }
}
