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

        @Test(
            "E13: with Copy chosen, Shift-Command-C keeps the palette and Return copies and closes it",
            .enabled(if: EndToEnd.testClipboard, "Copying needs an empty Mac clipboard."))
        func returnCopiesTheReply() async throws {
            try requireEmptyClipboard()
            defer { clearClipboard() }
            let server = try await ReplyServer.start(reply: Self.reply)
            defer { server.stop() }
            let saved = preferences(port: server.port, onReturn: "copy")
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await openQuickAI(over: "Reply: ", in: desktop)
                let field = desktop.search("ai")
                desktop.app.typeText("alpha")
                desktop.key(.return)
                let copy = desktop.button(startingWith: "Copy Response")
                try copy.requireVisible()
                desktop.command("c", shift: true)
                try await requireCopied()
                clearClipboard()
                // Typed after the copy, so a palette that closes on it would miss this.
                desktop.app.typeText("beta")
                try field.requireText("beta")
                desktop.command("a")
                desktop.key(.delete)
                try copy.requireVisible()
                desktop.key(.return)
                try field.requireGone()
                try await requireCopied()
                try desktop.note.requireText("Reply: ")
                #expect(!server.asked("beta"))
            }
        }

        @Test(
            "E12: with Copy chosen, the menu's copy closes the palette only when it shows Return",
            .enabled(if: EndToEnd.testClipboard, "Copying needs an empty Mac clipboard."))
        func theActionsMenuCopiesAsReturnDoes() async throws {
            try requireEmptyClipboard()
            defer { clearClipboard() }
            let server = try await ReplyServer.start(reply: Self.reply)
            defer { server.stop() }
            let saved = preferences(port: server.port, onReturn: "copy")
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await openQuickAI(over: "Reply: ", in: desktop)
                let field = desktop.search("ai")
                desktop.app.typeText("alpha")
                desktop.key(.return)
                try desktop.button(startingWith: "Copy Response").requireVisible()
                desktop.app.typeText("beta")
                try field.requireText("beta")
                try desktop.action("Copy Last Response")
                try await requireCopied()
                clearClipboard()
                // Typed after the copy, so a palette that closes on it would miss this.
                desktop.app.typeText("s")
                try field.requireText("betas")
                desktop.command("a")
                desktop.key(.delete)
                try desktop.button(startingWith: "Copy Response").requireVisible()

                desktop.command("k")
                let row = desktop.button(startingWith: "Copy Last Response")
                try row.requireVisible()
                #expect((row.title + row.label).contains("↵"))
                desktop.key(.escape)
                try row.requireGone()
                try desktop.action("Copy Last Response")
                try field.requireGone()
                try await requireCopied()
                try desktop.note.requireText("Reply: ")
            }
        }

        @Test("E14: with Continue chosen, Return opens the conversation in the AI Chat window")
        func returnContinuesInTheWindow() async throws {
            let server = try await ReplyServer.start(reply: "Indeed")
            defer { server.stop() }
            let saved = preferences(port: server.port, onReturn: "continueInChat")
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await openQuickAI(over: "Reply: ", in: desktop)
                let field = desktop.search("ai")
                desktop.app.typeText("alpha")
                desktop.key(.return)
                try desktop.button(startingWith: "Continue in AI Chat").requireVisible()
                desktop.command("k")
                let copy = desktop.button(startingWith: "Copy Last Response")
                try copy.requireVisible()
                // The pill and the row share a title, and neither may show the row's own chord.
                let chord = NSPredicate(
                    format: "(title BEGINSWITH %@ AND title ENDSWITH 'J') OR (label BEGINSWITH %@ AND label ENDSWITH 'J')",
                    "Continue in AI Chat", "Continue in AI Chat")
                #expect(desktop.app.buttons.matching(chord).count == 0)
                desktop.key(.escape)
                try copy.requireGone()
                desktop.key(.return)
                try field.requireGone()
                let composer = desktop.app.textViews["Message"]
                try composer.requireText("")
                // The title is the model's own, so what a follow-up sends tells which chat this is.
                desktop.app.typeText("beta")
                try composer.requireText("beta")
                desktop.key(.return)
                try composer.requireText("")
                let deadline = ContinuousClock.now + .seconds(5)
                while !server.asked("beta"), ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(20))
                }
                #expect(server.turns(asking: "beta").first?.texts == ["alpha", "Indeed", "beta"])
                try desktop.note.requireText("Reply: ")
            }
        }

        @Test("E15: with Continue chosen, Return still sends what is typed and opens no window")
        func returnStillSendsADraft() async throws {
            let server = try await ReplyServer.start(reply: "Indeed")
            defer { server.stop() }
            let saved = preferences(port: server.port, onReturn: "continueInChat")
            try await EndToEnd.run(.expanded, saved: { _ in saved }) { desktop in
                try await openQuickAI(over: "Reply: ", in: desktop)
                let field = desktop.search("ai")
                desktop.app.typeText("alpha")
                desktop.key(.return)
                let continues = desktop.button(startingWith: "Continue in AI Chat")
                try continues.requireVisible()
                desktop.app.typeText("beta")
                try desktop.button(startingWith: "Send").requireVisible()
                desktop.key(.return)
                try field.requireText("")
                // Back once the second reply is in, which a closed palette could not show.
                try continues.requireVisible()
                #expect(server.asked("beta"))
                #expect(!desktop.app.textViews["Message"].exists)
            }
        }

        // MARK: Setup

        private func requireCopied(sourceLocation: SourceLocation = #_sourceLocation) async throws {
            // swiftlint:disable:next test_shared_pasteboard
            let board = NSPasteboard.general
            let deadline = ContinuousClock.now + .seconds(5)
            while board.string(forType: .string) != Self.reply, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(board.string(forType: .string) == Self.reply, sourceLocation: sourceLocation)
        }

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

        private func preferences(port: UInt16, onReturn: String = "paste") -> [String: Any] {
            let connection = """
                [{"id":"\(Self.connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(Self.connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true, "notesEnabled": true,
                "aiDisabledRoutes": ["appleIntelligence"], "aiConnections": Data(connection.utf8),
                "aiDefaultModel": Data(model.utf8), "quickAIDefaultAction": onReturn
            ]
        }
    }
}
