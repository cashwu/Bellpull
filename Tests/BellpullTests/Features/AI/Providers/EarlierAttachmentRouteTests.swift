import Foundation
import Testing

@testable import Bellpull

/// How each command is handed an earlier question's files. Numbers name the examples in
/// docs/superpowers/specs/2026-12-30-chat-earlier-attachments.md.
extension AISuite {
    @MainActor
    @Suite("Earlier attachments on the command routes", .timeLimit(.minutes(1)))
    struct EarlierAttachmentRouteTests {
        private static let first = AIImage(data: Data("first".utf8), mimeType: "image/png")
        private static let second = AIImage(data: Data("second".utf8), mimeType: "image/png")
        private static let pictured = [
            AIMessage(role: .user, text: "Look", images: [first]),
            AIMessage(role: .assistant, text: "Yes"),
            AIMessage(role: .user, text: "Compare", images: [second])
        ]
        private static let numbered =
            "User:\n(Attached: image 1)\nLook\n\nAssistant:\nYes\n\nUser:\n(Attached: image 2)\nCompare"

        // MARK: One prompt a turn

        @Test func e10ClaudeGetsEveryImageInOrderAndIsToldWhoseTheyAre() async throws {
            let sent = try await claude(Self.pictured)
            #expect(sent.images == ["first", "second"])
            #expect(sent.text.hasSuffix(Self.numbered))
        }

        @Test func e10OpenCodeGetsEveryImageInOrderAndIsToldWhoseTheyAre() async throws {
            let scratch = try ScratchDirectory("opencode")
            let stub = try await NodeScript("AI/opencode-stub.js", in: scratch, named: "opencode")
            let report = scratch.url.appending(path: "report.json")
            try await run(
                .openCode, Self.pictured, stub, in: scratch, ["TC_OPENCODE_STUB_REPORT": report.path])
            struct Report: Decodable {
                let prompt: String
                let files: [Data]
            }
            let sent = try JSONDecoder().decode(Report.self, from: Data(contentsOf: report))
            #expect(sent.files.map { String(decoding: $0, as: UTF8.self) } == ["first", "second"])
            #expect(sent.prompt.hasSuffix(Self.numbered))
        }

        @Test func e10AnEarlierImageGoesOutWithAQuestionThatHasNone() async throws {
            let sent = try await claude([
                AIMessage(role: .user, text: "", images: [Self.first, Self.second]),
                AIMessage(role: .assistant, text: "Yes"), AIMessage(role: .user, text: "And?")
            ])
            #expect(sent.images == ["first", "second"])
            #expect(
                sent.text.hasSuffix(
                    "User:\n(Attached: image 1, image 2)\n\nAssistant:\nYes\n\nUser:\nAnd?"))
        }

        @Test func e11ImagesOnlyOnTheNewestQuestionAreNotNumbered() async throws {
            let sent = try await claude([
                AIMessage(role: .user, text: "Hello"), AIMessage(role: .assistant, text: "Yes"),
                AIMessage(role: .user, text: "Look", images: [Self.first])
            ])
            #expect(sent.images == ["first"])
            #expect(sent.text.hasSuffix("User:\nHello\n\nAssistant:\nYes\n\nUser:\nLook"))
        }

        // MARK: Codex

        @Test func e12AFollowUpToATextFileStaysOnTheThreadThatHoldsIt() async throws {
            let file = AIDocument(data: Data("alpha".utf8), mimeType: "text/plain", name: "a.txt")
            let sent = try await codex(asking: ChatMessage(role: .user, text: "Read", documents: [file]))
            #expect(sent.count { $0.method == "thread/start" } == 1)
            #expect(!sent.contains { $0.method == "thread/inject_items" })
            let turns = sent.filter { $0.method == "turn/start" }
            #expect(turns.map { $0.text.contains("alpha") } == [true, false])
        }

        @Test func e12AFollowUpToAnImageStaysOnTheThreadThatHoldsIt() async throws {
            let sent = try await codex(
                asking: ChatMessage(role: .user, text: "Look", images: [Self.first]))
            #expect(sent.count { $0.method == "thread/start" } == 1)
            let turns = sent.filter { $0.method == "turn/start" }
            #expect(turns.map { $0.text.contains(Self.first.dataURL) } == [true, false])
        }

        @Test func e12ANewThreadIsHandedTheEarlierImage() async throws {
            let sent = try await codex(
                asking: ChatMessage(role: .user, text: "Look", images: [Self.first]), keepsThread: false)
            #expect(sent.count { $0.method == "thread/start" } == 2)
            let injected = try #require(sent.first { $0.method == "thread/inject_items" })
            #expect(injected.text.contains(Self.first.dataURL))
            #expect(injected.text.contains("Look"))
        }

        /// The same words with another picture are another conversation.
        @Test func e12AThreadHoldingAnotherImageIsNotContinued() async throws {
            let sent = try await codex(
                asking: ChatMessage(role: .user, text: "Look", images: [Self.first]),
                thenHolding: ChatMessage(role: .user, text: "Look", images: [Self.second]))
            #expect(sent.count { $0.method == "thread/start" } == 2)
            let injected = try #require(sent.first { $0.method == "thread/inject_items" })
            #expect(injected.text.contains(Self.second.dataURL))
        }

        // MARK: Setup

        private func claude(_ messages: [AIMessage]) async throws -> (text: String, images: [String]) {
            let scratch = try ScratchDirectory("claude")
            let stub = try await NodeScript("AI/claude-stub.js", in: scratch, named: "claude")
            let report = scratch.url.appending(path: "report.json")
            let reply = #"{"type":"result","subtype":"success","is_error":false}"# + "\n"
            try await run(
                .claude, messages, stub, in: scratch,
                ["TC_CLAUDE_STUB_REPORT": report.path, "TC_CLAUDE_STUB_REPLY": reply])
            struct Report: Decodable {
                struct Block: Decodable {
                    struct Source: Decodable { let data: Data }
                    let text: String?
                    let source: Source?
                }
                let prompt: [Block]
            }
            let blocks = try JSONDecoder().decode(Report.self, from: Data(contentsOf: report)).prompt
            return (
                blocks.compactMap(\.text).joined(),
                blocks.compactMap(\.source).map { String(decoding: $0.data, as: UTF8.self) }
            )
        }

        private func run(
            _ kind: InstalledAIKind, _ messages: [AIMessage], _ stub: NodeScript,
            in scratch: ScratchDirectory, _ environment: [String: String]
        ) async throws {
            let provider = InstalledCLIProvider(
                kind: kind, executable: stub.executable, model: "test/model", effort: nil,
                workspace: scratch.url, launch: InstalledAILaunch(environment: environment))
            for try await _ in provider.stream(AIRequest(messages: messages)) {}
        }

        private struct Call {
            let method: String
            /// The parameters as they went out, slashes as written.
            let text: String
        }

        /// Asks, then follows up on the same runner; `replacement` changes the first question between.
        private func codex(
            asking question: ChatMessage, keepsThread: Bool = true,
            thenHolding replacement: ChatMessage? = nil
        ) async throws -> [Call] {
            let scratch = try ScratchDirectory("codex")
            let stub = try await NodeScript("AI/codex-turn-stub.js", in: scratch, named: "codex")
            let report = scratch.url.appending(path: "report.jsonl")
            let launch = InstalledAILaunch(
                commandPath: stub.executable.path, environment: ["TC_CODEX_STUB_REPORT": report.path])
            let client = CodexAppServerClient(workspace: scratch.url.appending(path: "workspace"))
            client.launchSettings = { launch }
            defer { client.stop() }
            let runner = CodexTurnRunner(client: client)
            runner.connect = { _ in
                try await client.start()
                return []
            }
            client.onNotification = { runner.handle(method: $0, params: $1) }

            let limits = EarlierAttachments.Limits(.codex, isOnDevice: false)
            let id = UUID()
            let followUp = [
                replacement ?? question, ChatMessage(role: .assistant, text: "Yes"),
                ChatMessage(role: .user, text: "And?")
            ]
            for messages in [[question], followUp] {
                let request = AIRequest(
                    messages: ChatSession(messages: messages).requestMessages(attachments: limits),
                    conversationID: id)
                for try await _ in runner.stream(request, model: "test", effort: nil) {}
                if !keepsThread { runner.discardConversation(id: id) }
            }
            return try String(contentsOf: report, encoding: .utf8).split(separator: "\n").map { line in
                let call = try #require(
                    try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
                let params = try JSONSerialization.data(
                    withJSONObject: call["params"] ?? [:], options: .withoutEscapingSlashes)
                return Call(
                    method: try #require(call["method"] as? String),
                    text: String(decoding: params, as: UTF8.self))
            }
        }
    }
}
