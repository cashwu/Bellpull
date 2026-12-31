import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    /// Acting on another app's windows from the list. E14 of the design, against a real TextEdit.
    @MainActor
    @Suite(
        "Window Switcher Actions",
        // The same grant, and so the same switch, as the Command-Escape test.
        .enabled(if: EndToEnd.testCommandEscape, "Needs Accessibility for Bellpull Dev E2E."))
    struct WindowSwitchActionsTests {
        private static let file = "zq-saved.txt"
        private static let otherFile = "zq-other.txt"

        @Test("E14: a saved document closes behind the open list")
        func closesASavedDocument() async throws {
            try await run { desktop, textEdit in
                try await open([Self.file, Self.otherFile], in: desktop, textEdit)
                try await select(Self.file, in: desktop)
                desktop.app.typeKey("w", modifierFlags: [.control, .shift])
                try textEdit.windows[Self.file].requireGone()
                try desktop.app.staticTexts["No windows found"].requireVisible()
                try desktop.search("switchWindows").requireText(Self.file)
                #expect(textEdit.windows[Self.otherFile].exists)
            }
        }

        @Test("E14: a document with unsaved text comes forward with its question")
        func unsavedDocumentAsks() async throws {
            try await run { desktop, textEdit in
                try textEdit.windows["Untitled"].requireVisible()
                textEdit.typeText("draft")
                try await select("Untitled", in: desktop)
                desktop.app.typeKey("w", modifierFlags: [.control, .shift])
                try desktop.search("switchWindows").requireGone()
                let sheet = textEdit.sheets.firstMatch
                try sheet.requireVisible()
                #expect(textEdit.wait(for: .runningForeground, timeout: 4))
                sheet.buttons["Delete"].click()
                try textEdit.windows["Untitled"].requireGone()
            }
        }

        @Test("E14: fullscreen is entered from the list, and the window comes forward")
        func entersFullScreen() async throws {
            try await run { desktop, textEdit in
                try await open([Self.file], in: desktop, textEdit)
                let window = textEdit.windows[Self.file]
                let screen = try #require(NSScreen.main).frame.width
                #expect(window.frame.width < screen)
                try await select(Self.file, in: desktop)
                desktop.app.typeKey("f", modifierFlags: [.control, .shift])
                try desktop.search("switchWindows").requireGone()
                #expect(textEdit.wait(for: .runningForeground, timeout: 4))
                try #require(window.wait(for: \.frame.width, toEqual: screen, timeout: 8))
            }
        }

        private func run(
            _ steps: @MainActor (Desktop, XCUIApplication) async throws -> Void
        ) async throws {
            // The user's own documents are not the test's to close.
            try #require(
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").isEmpty,
                "Quit TextEdit before running this test")
            try await EndToEnd.run(.expanded, preferences: ["navigationEnabled": "YES"]) { desktop in
                let textEdit = XCUIApplication(bundleIdentifier: "com.apple.TextEdit")
                // Starts on one empty document, and neither restores the user's nor leaves its own.
                // Tabs would put two documents in one window, whatever the Mac prefers.
                textEdit.launchArguments = [
                    "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES",
                    "-NSQuitAlwaysKeepsWindows", "NO", "-AppleWindowTabbingMode", "manual",
                    "-NSShowAppCentricOpenPanelInsteadOfUntitledFile", "NO"
                ]
                textEdit.launch()
                defer { textEdit.terminate() }
                try await steps(desktop, textEdit)
            }
        }

        private func open(
            _ names: [String], in desktop: Desktop, _ textEdit: XCUIApplication
        ) async throws {
            let files = names.map { desktop.home.appending(path: $0) }
            for file in files { try Data("Saved".utf8).write(to: file) }
            let app = try #require(
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").first?
                    .bundleURL)
            _ = try await NSWorkspace.shared.open(files, withApplicationAt: app, configuration: .init())
            for name in names { try textEdit.windows[name].requireVisible() }
        }

        private func select(_ title: String, in desktop: Desktop) async throws {
            let list = desktop.search("switchWindows")
            // The palette hid when TextEdit took the focus.
            try await desktop.reopen()
            try desktop.launch("Switch Windows")
            try list.requireText("")
            desktop.app.typeText(title)
            try list.requireText(title)
            try desktop.app.staticTexts[title].requireVisible()
        }
    }
}
