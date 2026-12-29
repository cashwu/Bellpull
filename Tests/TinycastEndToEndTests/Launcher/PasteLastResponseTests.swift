import AppKit
import Network
import Synchronization
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Quick AI's reply pasted into the note behind it. The example numbers are the design's.
    @MainActor
    @Suite("Paste Last Response")
    struct PasteLastResponseTests {
        private static let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
        private static let reply = "**Yes**"

        @Test(
            "E6: Return over an empty field pastes the reply at the note's caret and closes the palette",
            .enabled(if: EndToEnd.testClipboard, "Pasting needs an empty Mac clipboard."))
        func returnPastesTheReply() async throws {
            try requireEmptyClipboard()
            defer { clearClipboard() }
            let server = try await ReplyServer.start(reply: Self.reply)
            defer { server.stop() }
            try await EndToEnd.run(.expanded, saved: { _ in preferences(port: server.port) }) { desktop in
                try await openQuickAI(over: "Reply: ", in: desktop)
                let field = desktop.search("ai")
                desktop.app.typeText("alpha")
                try desktop.button(startingWith: "Send").requireVisible()
                desktop.key(.return)
                try desktop.button(startingWith: "Paste").requireVisible()
                desktop.key(.return)
                try field.requireGone()
                try desktop.note.requireText("Reply: " + Self.reply)
            }
        }

        @Test(
            "E7: Command-Return pastes over a typed question and does not send it",
            .enabled(if: EndToEnd.testClipboard, "Pasting needs an empty Mac clipboard."))
        func commandReturnPastesOverADraft() async throws {
            try await requirePasteOverADraft { $0.key(.return, .command) }
        }

        @Test(
            "E7: the actions menu pastes over a typed question and does not send it",
            .enabled(if: EndToEnd.testClipboard, "Pasting needs an empty Mac clipboard."))
        func theActionsMenuPastesOverADraft() async throws {
            try await requirePasteOverADraft { try $0.action("Paste Last Response") }
        }

        private func requirePasteOverADraft(_ paste: (Desktop) throws -> Void) async throws {
            try requireEmptyClipboard()
            defer { clearClipboard() }
            let server = try await ReplyServer.start(reply: Self.reply)
            defer { server.stop() }
            try await EndToEnd.run(.expanded, saved: { _ in preferences(port: server.port) }) { desktop in
                try await openQuickAI(over: "Reply: ", in: desktop)
                let field = desktop.search("ai")
                desktop.app.typeText("alpha")
                desktop.key(.return)
                try desktop.button(startingWith: "Paste").requireVisible()
                desktop.app.typeText("beta")
                try field.requireText("beta")
                try desktop.button(startingWith: "Send").requireVisible()
                try paste(desktop)
                try field.requireGone()
                try desktop.note.requireText("Reply: " + Self.reply)
                #expect(server.asked("alpha"))
                #expect(!server.asked("beta"))
            }
        }

        @Test("E8: after a reply that failed, neither key pastes and the palette stays")
        func aFailedReplyIsNotPasted() async throws {
            // Nothing listens on the discard port, so the reply fails.
            try await EndToEnd.run(.expanded, saved: { _ in preferences(port: 9) }) { desktop in
                try await openQuickAI(over: "Reply: ", in: desktop)
                let field = desktop.search("ai")
                desktop.app.typeText("alpha")
                desktop.key(.return)
                try field.requireText("")
                try desktop.button(startingWith: "Stop").requireGone()
                try desktop.button(startingWith: "Send").requireVisible()
                desktop.key(.return)
                desktop.key(.return, .command)
                // Typed after both keys, so by now either paste would have closed the palette.
                desktop.app.typeText("beta")
                try field.requireText("beta")
                try desktop.note.requireText("Reply: ")

                desktop.command("k")
                try desktop.button(startingWith: "Copy Last Response").requireVisible()
                try desktop.button(startingWith: "Paste Last Response").requireGone()
                desktop.key(.escape)
            }
        }

        // MARK: Setup

        /// A paste goes through the Mac's clipboard, so what someone copied is never replaced.
        private func requireEmptyClipboard() throws {
            // swiftlint:disable:next test_shared_pasteboard
            try #require(
                NSPasteboard.general.types?.isEmpty != false, "Pasting requires an empty clipboard.")
        }

        private func clearClipboard() {
            // swiftlint:disable:next test_shared_pasteboard
            let board = NSPasteboard.general
            if board.string(forType: .string) == Self.reply { board.clearContents() }
        }

        private func openQuickAI(over note: String, in desktop: Desktop) async throws {
            try desktop.launch("Create Note")
            try desktop.note.requireText("")
            desktop.app.typeText(note)
            try desktop.note.requireText(note)
            try await desktop.reopen(url: URL(string: "tinycast-dev-e2e://command/ai-chat"))
            try desktop.search("ai").requireText("")
        }

        private func preferences(port: UInt16) -> [String: Any] {
            let connection = """
                [{"id":"\(Self.connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(Self.connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true, "notesEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"], "aiConnections": Data(connection.utf8),
                "aiDefaultModel": Data(model.utf8)
            ]
        }
    }
}

/// An OpenAI-compatible provider on this Mac that answers every question with the same reply.
private final class ReplyServer: Sendable {
    private let listener: NWListener
    private let reply: String
    private let bodies = Mutex<[String]>([])

    var port: UInt16 { listener.port?.rawValue ?? 0 }

    private init(reply: String) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        self.reply = reply
    }

    static func start(reply: String) async throws -> ReplyServer {
        let server = try ReplyServer(reply: reply)
        let states = AsyncStream<NWListener.State> { continuation in
            server.listener.stateUpdateHandler = { continuation.yield($0) }
        }
        server.listener.newConnectionHandler = { [weak server] connection in
            connection.start(queue: .global())
            server?.receive(on: connection, after: Data())
        }
        server.listener.start(queue: .global())
        for await state in states {
            if case .failed(let error) = state { throw error }
            if case .ready = state { break }
        }
        return server
    }

    func stop() { listener.cancel() }

    func asked(_ question: String) -> Bool {
        bodies.withLock { $0.contains { $0.contains(question) } }
    }

    private func receive(on connection: NWConnection, after earlier: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, ended, error in
            let request = earlier + (data ?? Data())
            if let body = Self.body(of: request) {
                self.bodies.withLock { $0.append(body) }
                self.answer(on: connection)
            } else if ended || error != nil {
                connection.cancel()
            } else {
                self.receive(on: connection, after: request)
            }
        }
    }

    /// Nil until the whole request is in; only a question counts, as other tools probe open ports.
    private static func body(of request: Data) -> String? {
        let text = String(decoding: request, as: UTF8.self)
        guard text.hasPrefix("POST /v1/chat/completions "), let head = text.range(of: "\r\n\r\n") else {
            return nil
        }
        let length = text[..<head.lowerBound].components(separatedBy: "\r\n")
            .first { $0.lowercased().hasPrefix("content-length:") }
            .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) }
        let body = text[head.upperBound...]
        guard let length, body.utf8.count >= length else { return nil }
        return String(body)
    }

    private func answer(on connection: NWConnection) {
        let chunk = #"{"choices":[{"delta":{"content":"\#(reply)"}}]}"#
        let response = """
            HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n\
            data: \(chunk)\n\ndata: [DONE]\n\n
            """
        connection.send(
            content: Data(response.utf8), contentContext: .finalMessage, isComplete: true,
            completion: .contentProcessed { _ in connection.cancel() })
    }
}
