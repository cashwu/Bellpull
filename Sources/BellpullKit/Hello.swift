// Adapted from Tinycast v0.23.0, TinycastProtocol 1.0.0 (ExtensionWire and ExtensionUI).
// Copyright (C) 2026 Abue Ammar. AGPL-3.0, see LICENSE.
import Foundation
import ProcessIO

/// A single plain-text detail with one action. stdout is reserved for protocol frames.
public enum Hello {
    public static let maximumFrameBytes = 8 << 20

    public static func run(actionTitle: (String) -> String, _ greeting: (String, Int) -> String) throws {
        func read() throws -> Message? {
            try PipeFraming.read(Message.self, from: .standardInput, maximum: maximumFrameBytes)
        }
        guard let start = try read(), start.type == .start, start.api == "1.0",
            start.command == "hello", let locale = start.locale
        else { throw CocoaError(.fileReadCorruptFile) }

        let title = actionTitle(locale)
        var revision = 1
        func render() throws {
            let detail = Detail(markdown: greeting(locale, revision - 1), actions: [Action(id: "greet", title: title)])
            try PipeFraming.write(
                Render(revision: revision, ui: detail), to: .standardOutput, maximum: maximumFrameBytes)
        }
        try render()
        while let message = try read() {
            if message.type == .stop { return }
            guard message.type == .event, message.revision == revision,
                message.input == Input(type: "action", action: "greet")
            else { continue }
            revision += 1
            try render()
        }
    }

    fileprivate struct Input: Codable, Equatable, Sendable {
        let type: String
        let action: String
    }

    public struct Message: Codable, Sendable {
        fileprivate enum Kind: String, Codable { case start, event, stop }
        fileprivate let type: Kind
        fileprivate var api: String?
        fileprivate var command: String?
        fileprivate var reason: String?
        fileprivate var preferences: [String: String]?
        fileprivate var dataFolder: URL?
        fileprivate var locale: String?
        fileprivate var appearance: String?
        fileprivate var revision: Int?
        fileprivate var input: Input?

        public static func start(locale: String, dark: Bool, dataFolder: URL) -> Self {
            Self(type: .start, api: "1.0", command: "hello", reason: "user", preferences: [:],
                dataFolder: dataFolder, locale: locale, appearance: dark ? "dark" : "light")
        }

        public static func event(revision: Int, action: String) -> Self {
            Self(type: .event, revision: revision, input: Input(type: "action", action: action))
        }

        public static var stop: Self { Self(type: .stop, reason: "closed") }
    }

    public struct Render: Codable, Sendable {
        public let type: String
        public let revision: Int
        public let ui: Detail

        fileprivate init(revision: Int, ui: Detail) {
            type = "render"
            self.revision = revision
            self.ui = ui
        }
    }

    public struct Detail: Codable, Sendable {
        public let type: String
        public let markdown: String
        public let isLoading: Bool
        public let actions: [Action]

        fileprivate init(markdown: String, actions: [Action]) {
            type = "detail"
            self.markdown = markdown
            isLoading = false
            self.actions = actions
        }
    }

    public struct Action: Codable, Sendable {
        public let id: String
        public let title: String
    }
}
