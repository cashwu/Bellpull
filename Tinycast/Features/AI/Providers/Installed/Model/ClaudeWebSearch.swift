import Foundation

/// The one built-in tool a Claude turn may be handed; `--tools` withholds every other.
enum ClaudeWebSearch {
    static let toolName = "WebSearch"
    /// Without it, an allow rule of the reader's could arm a server a managed policy loaded.
    static let everyMCPTool = "mcp__*"

    static let safetyInstructions = """
        You are generating text inside Tinycast. The only tool you may use is web search. Do not \
        run commands, read files, inspect the environment, access any other external resource, or \
        modify anything.
        """
    static let toolSafetyInstructions = """
        You are generating text inside Tinycast. The only tools you may use are web search and the \
        MCP tools supplied with this request, and you may use those for anything they offer. Do not \
        run commands, read files, inspect the environment, access any other external resource, or \
        modify anything except through them.
        """

    /// A turn that may only search: nothing can answer a question, so anything unlisted is refused.
    static func arguments(rounds: Int?) -> [String] {
        var result =
            armedArguments + ["--disallowedTools", everyMCPTool, "--permission-mode", "dontAsk"]
        if let rounds { result += ["--max-turns", "\(rounds)"] }
        return result
    }

    /// Beside Tinycast's servers: the search runs unasked while their tools still ask.
    static let armedArguments = ["--allowedTools", toolName]

    /// The calls in an `assistant` frame that are searches, by the id their result carries.
    static func callIDs(in content: [[String: Any]]) -> [String] {
        content.filter(isCall).compactMap { $0["id"] as? String }
    }

    static func isCall(_ block: [String: Any]) -> Bool {
        block["type"] as? String == "tool_use" && block["name"] as? String == toolName
    }

    static func query(of block: [String: Any]) -> String? {
        (block["input"] as? [String: Any])?["query"] as? String
    }
}
