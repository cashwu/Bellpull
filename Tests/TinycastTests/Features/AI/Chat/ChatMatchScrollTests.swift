import AppKit
import Foundation
import Observation
import SwiftUI
import Testing

@testable import Tinycast

extension AISuite {
    /// Where a transcript comes to rest while the search or the chat behind it changes.
    @MainActor
    @Suite("Chat match scrolling")
    struct ChatMatchScrollTests {
        private static let filler = String(repeating: "Some filler words to wrap over lines. ", count: 30)

        private static func chat(_ replies: [String], question: String = "Start") -> ChatSession {
            var session = ChatSession(createdAt: Date(timeIntervalSince1970: 1_000))
            session.append(ChatMessage(role: .user, text: question))
            for reply in replies + [filler, filler, filler] {
                session.append(ChatMessage(role: .assistant, text: reply))
            }
            return session
        }

        private static func holding(_ word: String) -> String { "\(filler)\n\nA \(word).\n\n\(filler)" }

        // MARK: Chat History's preview

        @Test("E13: the preview goes to the match of each chat and search, and back to the end without one")
        func thePreviewFollows() async throws {
            let scratch = try AIChatTests.ChatScratch()
            let defaults = try ScratchDefaults("chat-preview")
            let first = Self.chat([Self.holding("comet"), Self.holding("hangar")])
            let second = Self.chat([Self.filler, Self.holding("comet")])
            scratch.store.save(first)
            scratch.store.save(second)
            let model = PreviewModel(id: first.id, query: "comet")
            let stage = try Stage(
                PreviewHost(
                    model: model, history: scratch.store, chat: AIChatState(history: scratch.store),
                    settings: AISettingsStore(defaults: defaults.defaults)))
            await stage.settle()
            #expect(try stage.distance(to: "comet") < 30)
            model.id = second.id
            await stage.settle()
            #expect(try stage.distance(to: "comet") < 30)
            model.id = first.id
            await stage.settle()
            #expect(try stage.distance(to: "comet") < 30)
            model.query = "hangar"
            await stage.settle()
            #expect(try stage.distance(to: "hangar") < 30)
            model.query = "Start of"
            await stage.settle()
            #expect(stage.distanceFromEnd < 40)
        }

        // MARK: The window

        @Test("E10: the next match is shown whether it is in the same reply or another")
        func stepping() async throws {
            let session = Self.chat([
                Self.holding("comet") + "\n\n" + Self.holding("comet two"), Self.holding("comet three")
            ])
            let find = ChatFindState()
            find.carry("comet", into: session)
            let stage = try Stage(WindowHost(session: session, find: find))
            await stage.settle()
            #expect(try stage.distance(to: "comet.") < 30)
            find.step(1, in: session.messages)
            await stage.settle()
            #expect(try stage.distance(to: "comet two") < 30)
            find.step(1, in: session.messages)
            await stage.settle()
            #expect(try stage.distance(to: "comet three") < 30)
        }

        @Test("E10: opening the chat again goes back to its first match")
        func openingAgain() async throws {
            let session = Self.chat([Self.holding("comet")])
            let find = ChatFindState()
            find.carry("comet", into: session)
            let stage = try Stage(WindowHost(session: session, find: find))
            await stage.settle()
            stage.scroll.contentView.scroll(to: .zero)
            await stage.settle()
            #expect(try stage.distance(to: "comet") > 100)
            find.carry("comet", into: session)
            await stage.settle()
            #expect(try stage.distance(to: "comet") < 30)
        }

        @Test("E10: a long question is shown at the word, also as the search grows")
        func longQuestions() async throws {
            let lines = (1...300).map { $0 == 2 ? "clue" : $0 == 60 ? "comet" : "line \($0)" }
            let session = Self.chat([], question: lines.joined(separator: "\n"))
            let find = ChatFindState()
            find.carry("c", into: session)
            let stage = try Stage(WindowHost(session: session, find: find))
            await stage.settle()
            #expect(stage.offset < 60)
            find.query = "comet"
            await stage.settle()
            // Sixty lines of the question lie above the word, less half of the window.
            let line = (stage.height - 1) / 340
            #expect(stage.offset > 60 * line - 400 && stage.offset < 60 * line + 200, "\(stage.offset)")
            #expect(stage.offset > 300)
        }
    }
}

@MainActor
@Observable
private final class PreviewModel {
    var id: UUID
    var query: String

    init(id: UUID, query: String) {
        self.id = id
        self.query = query
    }
}

private struct PreviewHost: View {
    let model: PreviewModel
    let history: ChatHistoryStore
    let chat: AIChatState
    let settings: AISettingsStore

    var body: some View {
        ChatHistoryPreview(
            history: history, chat: chat, settings: settings, conversationID: model.id, query: model.query)
    }
}

private struct WindowHost: View {
    let session: ChatSession
    let find: ChatFindState

    var body: some View {
        ChatTranscriptView(
            messages: session.messages, status: nil, usage: nil, surface: .window,
            find: find.highlight(in: session))
    }
}

/// A transcript in a window that is never shown, measured once its scrolling has come to rest.
@MainActor
private final class Stage {
    private let mounted: MountedView

    init(_ view: some View) throws {
        mounted = MountedView(view, height: 400)
    }

    var scroll: NSScrollView { mounted.views(ofType: NSScrollView.self).first ?? NSScrollView() }
    var offset: CGFloat { scroll.contentView.bounds.minY }
    var height: CGFloat { scroll.documentView?.frame.height ?? 0 }
    var distanceFromEnd: CGFloat { abs(height - scroll.contentView.bounds.height - offset) }

    func settle() async {
        for _ in 0..<60 {
            try? await Task.sleep(for: .milliseconds(10))
            mounted.render()
        }
    }

    /// How far a reply's words are from the middle of what is visible.
    func distance(to words: String) throws -> CGFloat {
        let reply = try #require(
            mounted.views(ofType: ChatSelectableTextView.self).first { $0.string.contains(words) })
        let layout = try #require(reply.layoutManager)
        let container = try #require(reply.textContainer)
        let glyphs = layout.glyphRange(
            forCharacterRange: (reply.string as NSString).range(of: words), actualCharacterRange: nil)
        let drawn = layout.boundingRect(forGlyphRange: glyphs, in: container)
        let visible = scroll.contentView
        return abs(reply.convert(drawn, to: visible).midY - visible.bounds.midY)
    }
}
