import Foundation
import Testing

@testable import Tinycast

/// Numbers name the examples in docs/superpowers/specs/2026-12-30-claude-web-search.md.
extension AISuite {
    @MainActor
    @Suite("Claude web search", .timeLimit(.minutes(1)))
    struct ClaudeWebSearchTests {
        // MARK: What the command is allowed

        @Test func e1OnlyWebSearchIsHandedOverAndNothingElseIsApproved() async throws {
            let turn = try await ClaudeTurn()
            _ = try await turn.run(webSearch: true)
            let report = try turn.report()
            #expect(report.values(after: "--tools") == ["WebSearch"])
            #expect(report.values(after: "--allowedTools") == ["WebSearch"])
            #expect(report.values(after: "--permission-mode") == ["dontAsk"])
            #expect(report.values(after: "--disallowedTools") == ["mcp__*"])
            #expect(report.prompt.contains("The only tool you may use is web search."))
            #expect(report.asksForNamedSources)
            #expect(!report.prompt.contains("Do not invoke tools"))
        }

        @Test func e2WithSearchOffEveryToolStaysWithheld() async throws {
            let turn = try await ClaudeTurn()
            _ = try await turn.run(webSearch: false)
            let report = try turn.report()
            #expect(report.values(after: "--tools") == [""])
            #expect(report.values(after: "--disallowedTools") == ["*"])
            #expect(report.values(after: "--max-turns") == ["1"])
            #expect(!report.arguments.contains("--allowedTools"))
            #expect(report.prompt.contains("Do not invoke tools"))
            #expect(!report.asksForNamedSources)
        }

        @Test func e3BesideAServerTheSearchIsApprovedAndTheServerStillAsks() async throws {
            let turn = try await ClaudeTurn()
            _ = try await turn.run(webSearch: true, toolServers: Self.servers(rounds: 10))
            let report = try turn.report()
            #expect(report.values(after: "--tools") == ["WebSearch"])
            #expect(report.values(after: "--allowedTools") == ["WebSearch"])
            #expect(report.values(after: "--permission-prompt-tool") == ["stdio"])
            #expect(report.values(after: "--permission-mode") == ["default"])
            #expect(report.values(after: "--settings") == [#"{"permissions":{"ask":["mcp__files"]}}"#])
            #expect(!report.arguments.contains("--disallowedTools"))
            #expect(report.prompt.contains("web search and the MCP tools supplied with this request"))
            #expect(report.asksForNamedSources)
        }

        @Test func e2AServerWithSearchOffIsHandedNoBuiltInTool() async throws {
            let turn = try await ClaudeTurn()
            _ = try await turn.run(webSearch: false, toolServers: Self.servers(rounds: 10))
            let report = try turn.report()
            #expect(report.values(after: "--tools") == [""])
            #expect(!report.arguments.contains("--allowedTools"))
        }

        // MARK: Rounds

        @Test(arguments: [(AIToolRounds.fifty, ["50"]), (.unlimited, [])])
        func e4SearchesCountAgainstToolCallRounds(_ rounds: AIToolRounds, _ flag: [String]) async throws {
            let turn = try await ClaudeTurn()
            let scratch = try ScratchDefaults()
            let settings = AISettingsStore(defaults: scratch.defaults)
            settings.setInstalledProviderEnabled(true, for: .claude)
            settings.toolRounds = rounds
            let provider = try AIProviderFactory.make(
                selection: .claude(model: "haiku", effort: nil), settings: settings,
                subscription: ChatGPTSubscriptionManager(supportDirectory: turn.scratch.url),
                installedAI: turn.manager)
            _ = try await turn.run(webSearch: true, provider: provider)
            #expect(try turn.report().values(after: "--max-turns") == flag)
        }

        @Test func e5TheRoundCapSaysHowManyRoundsRan() async throws {
            let turn = try await ClaudeTurn(
                reply: #"{"type":"result","subtype":"error_max_turns","is_error":true}"# + "\n")
            await #expect(
                throws: AIProviderError.responseFailed(
                    String(localized: "Stopped after \(25) rounds of tool calls."))
            ) {
                _ = try await turn.run(webSearch: true)
            }
        }

        // MARK: The transcript

        /// The reply is a real one, recorded from the command.
        @Test func e6TheReplyShowsItsQueryAboveTheAnswer() async throws {
            let turn = try await ClaudeTurn()
            let events = try await turn.run(webSearch: true)
            let query = "latest stable Swift release version swift.org"
            let searched = try #require(events.firstIndex(of: .searched(nil)))
            let answered = try #require(
                events.firstIndex {
                    if case .text = $0 { true } else { false }
                })
            #expect(events.first == .searching(query))
            #expect(searched < answered)
            #expect(!events.contains { if case .toolResult = $0 { true } else { false } })
            #expect(events.last == .finished)
        }

        @Test func e7SearchesMadeTogetherFinishWithTheLastOfThem() async throws {
            let turn = try await ClaudeTurn(
                reply: ClaudeFrames.lines(
                    ClaudeFrames.calls([("s1", "WebSearch", "one"), ("s2", "WebSearch", "two")]),
                    ClaudeFrames.result("s1"), ClaudeFrames.result("s2"), ClaudeFrames.finished))
            let events = try await turn.run(webSearch: true)
            #expect(events == [.searching("one"), .searching("two"), .searched(nil), .finished])
        }

        @Test func e7TheFirstOfTwoResultsFinishesNeither() async throws {
            let turn = try await ClaudeTurn(
                reply: ClaudeFrames.lines(
                    ClaudeFrames.calls([("s1", "WebSearch", "one"), ("s2", "WebSearch", "two")]),
                    ClaudeFrames.result("s1"), ClaudeFrames.finished))
            let events = try await turn.run(webSearch: true)
            #expect(events == [.searching("one"), .searching("two"), .finished])
        }

        @Test func aFailedSearchFinishesLikeAnyOther() async throws {
            let turn = try await ClaudeTurn(
                reply: ClaudeFrames.lines(
                    ClaudeFrames.calls([("s1", "WebSearch", "one")]),
                    ClaudeFrames.result("s1", isError: true), ClaudeFrames.finished))
            let events = try await turn.run(webSearch: true)
            #expect(events == [.searching("one"), .searched(nil), .finished])
        }

        @Test func e8AServersCallKeepsItsOwnRowBesideASearch() async throws {
            let turn = try await ClaudeTurn(
                reply: ClaudeFrames.lines(
                    ClaudeFrames.calls([("t1", "mcp__files__read", ""), ("s1", "WebSearch", "one")]),
                    ClaudeFrames.result("t1"), ClaudeFrames.result("s1"), ClaudeFrames.finished))
            let events = try await turn.run(webSearch: true, toolServers: Self.servers(rounds: 10))
            #expect(
                Array(events.prefix(4)) == [
                    .toolCall(id: "t1", origin: "Files", title: "read"), .searching("one"),
                    .toolResult(id: "t1", isError: false), .searched(nil)
                ])
        }

        // MARK: Usage

        /// The result adds every round's prompt together, though each resends the one before.
        @Test func e10TheContextIsTheLastRoundsAndTheCostIsTheWholeReplys() async throws {
            let events = try await ClaudeTurn().run(webSearch: true)
            let usage = try #require(
                events.lazy.compactMap { if case .usage(let usage) = $0 { usage } else { nil } }.first)
            #expect(usage.contextTokens == 5361)
            #expect(usage.outputTokens == 382)
            #expect(usage.reasoningTokens == nil, "only the whole reply's is reported")
            #expect(abs((usage.costUSD ?? 0) - 0.01309567) < 1e-9)
        }

        /// Either model may run the search, and whichever does reads far more than a short chat.
        @Test(arguments: [("chat[1m]", "side"), ("chat", "side"), ("chat[1m]", "chat[1m]")])
        func e11TheWindowIsTheChatModelsWhicheverModelSearched(_ key: String, _ searcher: String) async throws {
            let models = [(key, 1_000_000), ("side", 200_000)].map { name, window in
                let prompt = name == searcher ? 14_705 : 4
                return #""\#(name)":{"inputTokens":\#(prompt),"contextWindow":\#(window)}"#
            }
            let turn = try await ClaudeTurn(
                reply: ClaudeFrames.lines(
                    #"{"type":"system","subtype":"init","model":"chat[1m]"}"#,
                    #"{"type":"result","subtype":"success","is_error":false,"usage":{"input_tokens":2},"#
                        + #""modelUsage":{\#(models.joined(separator: ","))}}"#))
            let events = try await turn.run(webSearch: true)
            #expect(events == [.usage(AIUsage(inputTokens: 2, contextWindow: 1_000_000)), .finished])
        }

        // MARK: What the composer offers

        @Test func e9TheClaudeCommandOffersWebSearch() {
            #expect(AIModelCapabilities.claudeCommand.webSearch)
        }

        private static func servers(rounds: Int?) -> AIToolServerSession {
            AIToolServerSession(rounds: rounds) {
                [
                    AIToolServer(
                        handle: "files", title: "Files",
                        transport: .command(path: "/usr/bin/true", arguments: [], environment: [:]))
                ]
            } consent: { _ in
                false
            }
        }
    }
}

private enum ClaudeFrames {
    static let finished = #"{"type":"result","subtype":"success","is_error":false}"#

    static func lines(_ frames: String...) -> String {
        frames.joined(separator: "\n") + "\n"
    }

    static func calls(_ calls: [(id: String, name: String, query: String)]) -> String {
        let blocks = calls.map {
            #"{"type":"tool_use","id":"\#($0.id)","name":"\#($0.name)","input":{"query":"\#($0.query)"}}"#
        }
        return #"{"type":"assistant","message":{"content":[\#(blocks.joined(separator: ","))]}}"#
    }

    static func result(_ id: String, isError: Bool = false) -> String {
        let block = #"{"type":"tool_result","tool_use_id":"\#(id)","is_error":\#(isError)}"#
        return #"{"type":"user","message":{"content":[\#(block)]}}"#
    }
}

/// One turn against a stand-in for the `claude` command, through the provider the app uses.
@MainActor
private struct ClaudeTurn {
    struct Report: Decodable {
        let arguments: [String]
        let prompt: String

        var asksForNamedSources: Bool {
            values(after: "--system-prompt").contains { $0.contains("the publication's name") }
        }

        func values(after flag: String) -> [String] {
            arguments.indices.filter { arguments[$0] == flag && $0 + 1 < arguments.count }
                .map { arguments[$0 + 1] }
        }
    }

    let manager: InstalledAIManager
    let scratch: ScratchDirectory
    private let reportURL: URL

    init(reply: String? = nil) async throws {
        scratch = try ScratchDirectory("claude")
        let stub = try await NodeScript("AI/claude-stub.js", in: scratch, named: "claude")
        let reply = try reply ?? String(contentsOf: Fixture.url("AI/claude-web-search.jsonl"), encoding: .utf8)
        let reportURL = scratch.url.appending(path: "report.json")
        self.reportURL = reportURL
        manager = InstalledAIManager(supportDirectory: scratch.url)
        manager.launchSettings = { _ in
            InstalledAILaunch(
                commandPath: stub.executable.path,
                environment: ["TC_CLAUDE_STUB_REPORT": reportURL.path, "TC_CLAUDE_STUB_REPLY": reply])
        }
    }

    func run(webSearch: Bool, toolServers: AIToolServerSession? = nil) async throws -> [AIStreamEvent] {
        try await run(
            webSearch: webSearch,
            provider: manager.provider(
                kind: .claude, model: "haiku", effort: nil, toolServers: toolServers))
    }

    func run(webSearch: Bool, provider: any AIProvider) async throws -> [AIStreamEvent] {
        var events: [AIStreamEvent] = []
        let request = AIRequest(messages: [AIMessage(role: .user, text: "Hello")], webSearch: webSearch)
        for try await event in provider.stream(request) { events.append(event) }
        return events
    }

    func report() throws -> Report {
        try JSONDecoder().decode(Report.self, from: Data(contentsOf: reportURL))
    }
}
