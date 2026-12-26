import Testing
import XCUIAutomation

extension DesktopTests {
    /// Editing an alias from the actions menu. The example numbers are the design's.
    @MainActor
    @Suite("Aliases")
    struct AliasTests {
        private let features = ["quicklinksEnabled": "YES", "emojiEnabled": "YES"]

        @Test("E1, E4, E10: an alias is added, kept on Escape and removed", arguments: Launch.palettes)
        func anAliasIsAddedKeptOnEscapeAndRemoved(_ layout: Launch) async throws {
            try await EndToEnd.run(layout) { desktop in
                let search = desktop.search()
                let history = desktop.app.staticTexts["Calculator History"]
                let tag = desktop.app.staticTexts["zq"]
                try desktop.find("Calculator History")
                try desktop.action("Add Alias")
                try answer(desktop, from: "", with: "zq", then: .return)
                try search.requireText("Calculator History")
                try tag.requireVisible()

                desktop.key(.escape)
                try search.requireText("")
                desktop.app.typeText("zq")
                try search.requireText("zq")
                try history.requireVisible()
                try tag.requireVisible()

                try desktop.action("Edit Alias")
                try answer(desktop, from: "zq", with: "other", then: .escape)
                try search.requireText("zq")
                try tag.requireVisible()
                try history.requireVisible()

                try desktop.action("Edit Alias")
                try answer(desktop, from: "zq", with: "", then: .return)
                try history.requireGone()
                try search.requireText("zq")
                // Which row is next depends on the Mac's own apps and languages, but one is selected.
                desktop.command("k")
                try desktop.app.textFields["Search for actions…"].requireText("")
                try desktop.button(startingWith: "Edit Alias").requireGone()
            }
        }

        @Test("E1: Return opens the row its new alias finds first", arguments: Launch.palettes)
        func theNewAliasFindsItsRowFirst(_ layout: Launch) async throws {
            try await EndToEnd.run(layout) { desktop in
                try desktop.find("Calculator History")
                try desktop.action("Add Alias")
                try answer(desktop, from: "", with: "zq", then: .return)
                desktop.key(.escape)
                try desktop.search().requireText("")
                desktop.app.typeText("zq")
                try desktop.app.staticTexts["Calculator History"].requireVisible()
                desktop.key(.return)
                try desktop.search("calculatorHistory").requireVisible()
            }
        }

        @Test("E9: the highlight follows the row its alias moved to the top", arguments: Launch.palettes)
        func theHighlightFollowsTheRowToTheTop(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, preferences: features) { desktop in
                let search = desktop.search()
                desktop.app.typeText("search")
                try search.requireText("search")
                let links = desktop.app.staticTexts["Search Quicklinks"]
                let emoji = desktop.app.staticTexts["Search Emoji & Symbols"]
                try links.requireVisible()
                try emoji.requireVisible()
                try #require(emoji.frame.midY < links.frame.midY)
                links.rightClick()
                try desktop.app.textFields["Search for actions…"].requireText("")
                desktop.app.typeText("Add Alias")
                try desktop.button(startingWith: "Add Alias").requireVisible()
                desktop.key(.return)
                try answer(desktop, for: "Search Quicklinks", from: "", with: "search", then: .return)
                try search.requireText("search")
                desktop.key(.return)
                try desktop.search("quicklinks").requireVisible()
            }
        }

        @Test("E11: the highlight stays on the row below a typed address", arguments: Launch.palettes)
        func theHighlightStaysBelowATypedAddress(_ layout: Launch) async throws {
            try await EndToEnd.run(layout) { desktop in
                let search = desktop.search()
                try desktop.find("Calculator History")
                try desktop.action("Add Alias")
                try answer(desktop, from: "", with: "example.com/a", then: .return)
                desktop.key(.escape)
                try search.requireText("")
                desktop.app.typeText("example.com")
                try search.requireText("example.com")
                let history = desktop.app.staticTexts["Calculator History"]
                try history.requireVisible()
                desktop.key(.downArrow)
                try desktop.action("Edit Alias")
                try answer(desktop, from: "example.com/a", with: "example.com", then: .return)
                try search.requireText("example.com")
                try history.requireVisible()
                desktop.key(.return)
                try desktop.search("calculatorHistory").requireVisible()
            }
        }

        /// Types over the dialog's text, proving the field took focus, then waits for it to close.
        private func answer(
            _ desktop: Desktop, for name: String = "Calculator History", from current: String, with text: String,
            then key: XCUIKeyboardKey
        ) throws {
            let field = desktop.app.textFields["alias.field"]
            try field.requireText(current)
            try desktop.app.staticTexts["Alias for \(name)"].requireVisible()
            let hint = desktop.app.staticTexts["Clear the field to remove the alias."]
            #expect(hint.exists == !current.isEmpty)
            desktop.command("a")
            if text.isEmpty { desktop.key(.delete) } else { desktop.app.typeText(text) }
            try field.requireText(text)
            desktop.key(key)
            try field.requireGone()
        }
    }
}
