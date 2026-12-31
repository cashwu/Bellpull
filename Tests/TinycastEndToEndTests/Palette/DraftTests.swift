import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Drafts")
    struct DraftTests {
        private let features = [
            "quicklinksEnabled": "YES", "snippetsEnabled": "YES", "customCommandsEnabled": "YES"
        ]

        @Test("E1, E9, E29, E30: a form left unsaved waits in the launcher", arguments: Launch.palettes)
        func leavingAFormListsItAndOpeningADraftSelectsIt(_ layout: Launch) async throws {
            let preferences = features.merging(["popToRootTimeout": "90"]) { $1 }
            try await EndToEnd.run(layout, preferences: preferences) { desktop in
                try desktop.launch("Create Quicklink")
                let link = desktop.app.textViews["Quicklink link"]
                try link.requireText("")
                desktop.app.typeText("https://a.com")
                try link.requireText("https://a.com")
                desktop.key(.leftArrow)
                desktop.key(.leftArrow)
                desktop.command("w")
                try link.requireGone()
                try await desktop.reopen()
                try link.requireText("https://a.com")
                desktop.app.typeText("x")
                try link.requireText("https://a.cxom")

                try leaveForm(desktop, for: "Create Quicklink", layout)
                try desktop.app.staticTexts["Drafts"].requireVisible()
                try desktop.app.staticTexts["Untitled"].requireVisible()
                desktop.key(.return)
                try link.requireText("https://a.cxom")
                desktop.key(.escape)
                try desktop.search().requireText("")

                try desktop.launch("Create Snippet")
                let template = desktop.app.textViews["Snippet template"]
                try fill(template, "Hello", name: "Greeting", in: desktop)
                try leaveForm(desktop, for: "Create Snippet", layout)
                let older = desktop.app.staticTexts["Untitled"]
                let newer = desktop.app.staticTexts["Greeting"]
                try newer.requireVisible()
                try #require(newer.frame.midY < older.frame.midY)
                desktop.key(.downArrow)
                desktop.key(.return)
                try link.requireText("https://a.cxom")
                desktop.key(.escape)
                try showList(desktop, layout)
                try older.requireVisible()
                #expect(older.frame.midY < newer.frame.midY)

                // Deletes the selected row, so it also shows which one the form gave back.
                desktop.app.typeKey("x", modifierFlags: .control)
                try older.requireGone()
                try newer.requireVisible()
                desktop.key(.return)
                try template.requireText("Hello")
            }
        }

        @Test("E10: discarding a form asks first", arguments: Launch.palettes)
        func onlyAConfirmedDiscardDropsTheForm(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, preferences: features) { desktop in
                try desktop.launch("Create Quicklink")
                let link = desktop.app.textViews["Quicklink link"]
                try link.requireText("")
                desktop.app.typeText("https://a.com")
                try link.requireText("https://a.com")
                let discard = desktop.app.buttons["Discard"]
                desktop.app.typeKey("x", modifierFlags: .control)
                try discard.requireVisible()
                desktop.key(.escape)
                try discard.requireGone()
                try link.requireText("https://a.com")

                try desktop.action("Discard Draft")
                try discard.clickWhenReady()
                try link.requireGone()
                try desktop.search().requireText("Create Quicklink")
                desktop.key(.escape)
                try desktop.search().requireText("")
                try showList(desktop, layout)
                #expect(!desktop.app.staticTexts["Drafts"].exists)
            }
        }

        @Test("E9: the collapsed bar deletes no draft it doesn't show")
        func deletingInTheCollapsedBarKeepsTheDraft() async throws {
            try await EndToEnd.run(.compact, preferences: features) { desktop in
                try desktop.launch("Create Snippet")
                let template = desktop.app.textViews["Snippet template"]
                try fill(template, "Hello", name: "Greeting", in: desktop)
                desktop.key(.escape)
                try desktop.search().requireText("Create Snippet")
                desktop.key(.escape)
                try desktop.search().requireText("")
                let menu = desktop.app.buttons["palette.menu"]
                try menu.requireGone()
                desktop.app.typeKey("x", modifierFlags: .control)
                desktop.key(.delete, .command)
                desktop.key(.downArrow)
                try menu.requireVisible()
                try desktop.app.staticTexts["Greeting"].requireVisible()
                desktop.app.typeKey("x", modifierFlags: .control)
                try desktop.app.staticTexts["Greeting"].requireGone()
            }
        }

        @Test("E14: a pin leaves a snippet draft alone, an outside edit blocks it", arguments: Launch.palettes)
        func aSnippetDraftFollowsAPinAndRefusesToOverwriteTheFile(_ layout: Launch) async throws {
            try await EndToEnd.run(
                layout, preferences: features,
                prepare: { support in
                    let folder = support.appending(path: "Snippets")
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    for name in ["Ribbon", "Anchor"] {
                        try "Before".write(
                            to: folder.appending(path: "\(name).md"), atomically: true, encoding: .utf8)
                    }
                }
            ) { desktop in
                let folder = desktop.support.appending(path: "Snippets")
                let template = desktop.app.textViews["Snippet template"]
                let notice = desktop.app.staticTexts[
                    "This snippet changed after you started the draft, so the draft can’t be saved."]
                let browser = desktop.search("snippets")
                try desktop.launch("Search Snippets")
                try startDraft(of: "Ribbon", in: desktop)
                desktop.command(".")
                try desktop.app.staticTexts["Pinned"].requireVisible()
                desktop.command("e")
                try template.requireText("Draft")
                #expect(!notice.exists)
                desktop.key(.return, .command)
                try template.requireGone()
                let saved = try String(contentsOf: folder.appending(path: "Ribbon.md"), encoding: .utf8)
                #expect(saved.contains("Draft"))
                #expect(saved.contains("pinned: true"))

                desktop.command("a")
                desktop.key(.delete)
                try browser.requireText("")
                try startDraft(of: "Anchor", in: desktop)
                let file = folder.appending(path: "Anchor.md")
                try "Outside".write(to: file, atomically: true, encoding: .utf8)
                // The preview shows once the app has read the new text.
                try desktop.app.descendants(matching: .any)
                    .matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", "Outside", "Outside"))
                    .firstMatch.requireVisible()
                desktop.command("e")
                try template.requireText("Draft")
                try notice.requireVisible()
                desktop.key(.return, .command)
                try template.requireText("Draft")
                #expect(try String(contentsOf: file, encoding: .utf8) == "Outside")

                desktop.key(.escape)
                try browser.requireText("Anchor")
                desktop.key(.escape)
                try browser.requireText("")
                desktop.key(.escape)
                try desktop.search().requireText("Search Snippets")
                desktop.key(.escape)
                try desktop.search().requireText("")
                try showList(desktop, layout)
                let drafts = desktop.app.staticTexts.matching(identifier: "Edit Snippet")
                try drafts.firstMatch.requireVisible()
                #expect(drafts.count == 1, "The saved snippet left a draft behind.")
            }
        }

        @Test(
            "E13, E29: a form gives back the favorite it opened from, and announces a change made there",
            arguments: Launch.palettes)
        func aFavoriteKeepsTheSelectionAndItsChangeIsAnnounced(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, preferences: features) { desktop in
                try desktop.launch("Create Custom Command")
                let name = desktop.app.textFields["Command name"]
                try name.requireText("")
                desktop.app.typeText("Zebra")
                try name.requireText("Zebra")
                desktop.key(.tab)
                desktop.key(.tab)
                desktop.app.typeText("true")
                try desktop.app.textViews["Shell command"].requireText("true")
                desktop.key(.return, .command)
                try name.requireGone()
                desktop.key(.escape)

                try desktop.find("Zebra")
                desktop.command("f", shift: true)
                desktop.key(.escape)
                try desktop.search().requireText("")
                try showList(desktop, layout)
                try desktop.app.staticTexts["Zebra"].requireVisible()
                #expect(!desktop.app.staticTexts["Drafts"].exists)
                desktop.command("e")
                try name.requireText("Zebra")
                desktop.command("a")
                desktop.app.typeText("Renamed")
                try name.requireText("Renamed")
                desktop.key(.escape)
                try desktop.search().requireText("")
                if layout == .compact {
                    // The bar collapsed again, so the list starts over on the draft.
                    try showList(desktop, layout)
                    desktop.key(.downArrow)
                }
                // Hides an entry only, so the draft now above it can't be the selected row.
                desktop.command("h", shift: true)
                try desktop.app.staticTexts["Zebra"].requireGone()
                desktop.key(.upArrow)
                try desktop.app.staticTexts["Renamed"].requireVisible()
                desktop.key(.return)
                try name.requireText("Renamed")
                try desktop.app.staticTexts[
                    "This item changed after you started the draft. Saving overwrites those changes."
                ].requireVisible()
            }
        }

        @Test("E3, E7: each form keeps a draft, and a link starts one more", arguments: Launch.palettes)
        func everyFormKeepsItsOwnDraftBesideOneFromALink(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, preferences: features) { desktop in
                try desktop.launch("Create Quicklink")
                let link = desktop.app.textViews["Quicklink link"]
                try fill(link, "https://a.com", name: "Atlas", in: desktop)
                try leaveForm(desktop, for: "Create Quicklink", layout)
                try desktop.launch("Create Snippet")
                let template = desktop.app.textViews["Snippet template"]
                try fill(template, "Hello", name: "Greeting", in: desktop)
                try leaveForm(desktop, for: "Create Snippet", layout)
                try desktop.launch("Create Custom Command")
                let command = desktop.app.textFields["Command name"]
                try command.requireText("")
                desktop.app.typeText("Build")
                try command.requireText("Build")
                desktop.command("w")
                try command.requireGone()

                let url = try #require(
                    URL(string: "tinycast-dev-e2e://command/create-snippet?fallbackText=Linked"))
                try await desktop.reopen(url: url)
                try desktop.app.buttons["Run Once"].clickWhenReady()
                try fill(template, startingAt: "Linked", " text", name: "Fresh", in: desktop)
                desktop.command("w")
                try template.requireGone()
                try await desktop.reopen()
                try desktop.search().requireText("")
                try showList(desktop, layout)
                for title in ["Fresh", "Build", "Greeting", "Atlas"] {
                    try desktop.app.staticTexts[title].requireVisible()
                }
                try desktop.app.staticTexts["Greeting"].clickWhenReady()
                try template.requireText("Hello")
                desktop.key(.escape)
                try showList(desktop, layout)
                try desktop.app.staticTexts["Fresh"].clickWhenReady()
                try template.requireText("Linked text")
            }
        }

        /// Types into a form whose name field follows its first one.
        private func fill(
            _ field: XCUIElement, startingAt initial: String = "", _ text: String, name: String,
            in desktop: Desktop, sourceLocation: SourceLocation = #_sourceLocation
        ) throws {
            try field.requireText(initial, sourceLocation: sourceLocation)
            desktop.app.typeText(text)
            try field.requireText(initial + text, sourceLocation: sourceLocation)
            desktop.key(.tab)
            desktop.app.typeText(name)
        }

        /// Back through the search that opened the form, to the list an empty one shows.
        private func leaveForm(_ desktop: Desktop, for command: String, _ layout: Launch) throws {
            desktop.key(.escape)
            try desktop.search().requireText(command)
            desktop.key(.escape)
            try desktop.search().requireText("")
            try showList(desktop, layout)
        }

        private func showList(_ desktop: Desktop, _ layout: Launch) throws {
            try desktop.search().requireVisible()
            let menu = desktop.app.buttons["palette.menu"]
            if layout == .compact, !menu.exists { desktop.key(.downArrow) }
            try menu.requireVisible()
        }

        private func startDraft(of snippet: String, in desktop: Desktop) throws {
            let browser = desktop.search("snippets")
            try browser.requireText("")
            desktop.app.typeText(snippet)
            try browser.requireText(snippet)
            desktop.command("e")
            let template = desktop.app.textViews["Snippet template"]
            try template.requireText("Before")
            desktop.command("a")
            desktop.app.typeText("Draft")
            try template.requireText("Draft")
            desktop.key(.escape)
            try browser.requireText(snippet)
        }
    }
}
