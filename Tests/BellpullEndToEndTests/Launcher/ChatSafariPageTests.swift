import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    /// What ⇧⌘A attaches on both chat surfaces. The example numbers are the design's.
    @MainActor
    @Suite("Safari Page")
    struct ChatSafariPageTests {
        private static let safari = "com.apple.Safari"
        /// No page of someone's own is called this, since a tab with this title gets closed.
        private static let title = "Bellpull E2E Page"

        @Test(
            "E1: Safari's page goes with the question from Quick AI, and only once Return sends it",
            .enabled(if: EndToEnd.testSafari, "Starts Safari, which must be closed."))
        func quickAISendsSafarisPage() async throws {
            try requireSafariClosed()
            let html = "<title>\(Self.title)</title><p>Fast code.</p><br><br><br><p>Safe code.</p>"
            let server = try await ReplyServer.start(reply: "Yes", page: html)
            defer { server.stop() }
            try await EndToEnd.run(.expanded, saved: { _ in preferences(port: server.port) }) { desktop in
                let safari = try await openPage(on: server)
                defer { close(safari) }
                // Safari coming forward would close the palette.
                try pageWindow.requireVisible()
                try await openQuickAI(in: desktop)
                desktop.app.typeText("Sum up")
                desktop.command("a", shift: true)
                try desktop.button(startingWith: "Current Safari Page").requireVisible()
                #expect(!control("Attached \(Self.title)", in: desktop.app).exists)
                desktop.key(.return)
                // Long enough to answer macOS, which asks the first time this app controls Safari.
                try #require(control("Attached \(Self.title)", in: desktop.app).waitForExistence(timeout: 180))
                try desktop.search("ai").requireText("Sum up")
                #expect(!server.asked("Fast code."))
                desktop.key(.return)
                try control("Yes", in: desktop.app).requireVisible()
                #expect(server.asked("Attached web page: \(Self.title)"))
                #expect(server.asked("page.html"))
                #expect(server.asked(#"Fast code.\n\nSafe code."#))
            }
        }

        @Test(
            "E3: with Safari closed it says so, attaches nothing and leaves Safari closed",
            .enabled(if: EndToEnd.testSafari, "Safari must be closed."))
        func aClosedSafariStaysClosed() async throws {
            try requireSafariClosed()
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                try await openQuickAI(in: desktop)
                desktop.command("a", shift: true)
                try desktop.button(startingWith: "Current Safari Page").requireVisible()
                desktop.key(.return)
                try desktop.app.staticTexts["Safari has no web page open."].requireVisible()
                try requireSafariClosed()
            }
        }

        @Test(
            "E3: with Safari running and no window open it says so",
            .enabled(if: EndToEnd.testSafari, "Starts Safari, which must be closed."))
        func aSafariWithNoWindowHasNoPage() async throws {
            try requireSafariClosed()
            let server = try await ReplyServer.start(page: "<title>\(Self.title)</title><p>Fast code.</p>")
            defer { server.stop() }
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                let safari = try await openPage(on: server)
                defer { close(safari) }
                try pageWindow.requireVisible()
                let browser = XCUIApplication(bundleIdentifier: Self.safari)
                // Safari may restore this page from an earlier run. Only tabs with its title are closed.
                for _ in 0..<5 where pageWindow.exists {
                    try #require(browser.windows.count == 1)
                    browser.typeKey("w", modifierFlags: .command)
                    _ = browser.windows.firstMatch.waitForNonExistence(timeout: 1)
                }
                try browser.windows.firstMatch.requireGone()
                try await openQuickAI(in: desktop)
                desktop.command("a", shift: true)
                try desktop.button(startingWith: "Current Safari Page").requireVisible()
                desktop.key(.return)
                try desktop.app.staticTexts["Safari has no web page open."].requireVisible()
                #expect(!safari.isTerminated)
            }
        }

        @Test("R1: Quick AI chooses files from the same menu and keeps the typed line")
        func quickAIChoosesFiles() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                try await openQuickAI(in: desktop)
                desktop.app.typeText("Sum up")
                desktop.command("a", shift: true)
                try desktop.button(startingWith: "Attach Files…").requireVisible()
                desktop.key(.downArrow)
                desktop.key(.return)
                let cancel = desktop.app.buttons["Cancel"].firstMatch
                try cancel.requireVisible()
                // Not Escape, which is lost while the panel is still taking the keyboard.
                cancel.click()
                try cancel.requireGone()
                try desktop.search("ai").requireText("Sum up")
            }
        }

        @Test("E2: the window lists the page, files and a screenshot, and Escape attaches nothing")
        func theWindowListsThem() async throws {
            try await EndToEnd.run(.expanded, saved: { _ in preferences() }) { desktop in
                try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat-window"))
                let window = desktop.app.windows["New Chat"]
                try window.requireVisible()
                desktop.command("a", shift: true)
                try desktop.app.menuItems["Current Safari Page"].firstMatch.requireVisible()
                try desktop.app.menuItems["Attach Files…"].firstMatch.requireVisible()
                try desktop.app.menuItems["Screenshot…"].firstMatch.requireVisible()
                desktop.key(.escape)
                try desktop.app.menuItems["Current Safari Page"].firstMatch.requireGone()
                desktop.app.typeText("Still typing")
                try window.textViews["Message"].requireText("Still typing")
            }
        }

        // MARK: Setup

        private func requireSafariClosed(sourceLocation: SourceLocation = #_sourceLocation) throws {
            try #require(
                NSRunningApplication.runningApplications(withBundleIdentifier: Self.safari).isEmpty,
                "Safari must be closed.", sourceLocation: sourceLocation)
        }

        /// Served, since Safari may not read a file this sandboxed runner hands it.
        private func openPage(on server: ReplyServer) async throws -> NSRunningApplication {
            let page = try #require(URL(string: "http://127.0.0.1:\(server.port)/page.html"))
            let app = try #require(
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.safari))
            return try await NSWorkspace.shared.open(
                [page], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        }

        /// Safari puts the profile's name before the page's title.
        private var pageWindow: XCUIElement {
            XCUIApplication(bundleIdentifier: Self.safari).windows
                .matching(NSPredicate(format: "title CONTAINS %@", Self.title)).firstMatch
        }

        /// Waits for it to go, since the next test starts by checking that Safari is closed. ⌘Q, since
        /// Safari restores its windows after being killed.
        private func close(_ safari: NSRunningApplication) {
            // Quick AI, if still open, would take the ⌘Q meant for Safari.
            XCUIApplication(bundleIdentifier: EndToEnd.bundleID).terminate()
            XCUIApplication(bundleIdentifier: Self.safari).typeKey("q", modifierFlags: .command)
            let deadline = Date(timeIntervalSinceNow: 10)
            while !safari.isTerminated, Date() < deadline { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
            #expect(safari.isTerminated, "Safari must be closed by hand before the next run.")
        }

        private func openQuickAI(in desktop: Desktop) async throws {
            try await desktop.reopen(url: URL(string: "bellpull-dev-e2e://command/ai-chat"))
            try desktop.search("ai").requireText("")
        }

        /// The only provider is on this Mac; nothing listens on the default port, the discard one.
        private func preferences(port: UInt16 = 9) -> [String: Any] {
            let connection = "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33"
            let connections = """
                [{"id":"\(connection)","name":"Local","provider":"openAICompatible",\
                "baseURL":"http://127.0.0.1:\(port)/v1","models":["plain-1"],"visionModels":[]}]
                """
            let model = #"{"api":{"connection":"\#(connection)","model":"plain-1"}}"#
            return [
                "AppleLanguages": ["en"], "aiEnabled": true, "aiDisabledRoutes": ["appleIntelligence"],
                "aiConnections": Data(connections.utf8), "aiDefaultModel": Data(model.utf8)
            ]
        }

        private func control(_ title: String, in element: XCUIElement) -> XCUIElement {
            element.descendants(matching: .any).matching(
                NSPredicate(format: "title == %@ OR label == %@ OR value == %@", title, title, title)
            ).firstMatch
        }
    }
}
