import AppKit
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
            try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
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
