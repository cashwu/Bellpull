import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("Screenshots")
    struct ScreenshotTests {
        private static let command = "Search Screenshots"

        @Test("E2, E5: an image is found by the text in it", arguments: Launch.palettes)
        func foundByItsText(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, saved: { preferences(in: $0, isOn: true) }) { desktop in
                try draw("Invoice 8080", to: folder(in: desktop.home).appending(path: "one.png"))
                try draw("Garden Party", to: folder(in: desktop.home).appending(path: "two.png"))
                try desktop.launch(Self.command)
                let field = desktop.search("screenshots")
                try field.requireText("")
                let rows = desktop.app.staticTexts
                try #require(rows["one.png"].waitForExistence(timeout: 20))
                try rows["two.png"].requireVisible()

                desktop.app.typeText("invoice")
                try field.requireText("invoice")
                // Recognition waits for the keyboard to rest before it reads either image.
                try #require(rows["one.png"].waitForExistence(timeout: 60))
                try rows["two.png"].requireGone()

                desktop.app.typeText(" 9999")
                try field.requireText("invoice 9999")
                try rows["No screenshots found"].requireVisible()
                try rows["one.png"].requireGone()
            }
        }

        @Test("E32, E33, E35: Space previews, the arrows change the image, and typing keeps its spaces")
        func previewedWithSpace() async throws {
            try await EndToEnd.run(.expanded, saved: { preferences(in: $0, isOn: true) }) { desktop in
                // Small, so that the preview does not cover the image clicked below it.
                try draw("Invoice 8080", to: folder(in: desktop.home).appending(path: "one.png"), scale: 0.2)
                try draw("Garden Party", to: folder(in: desktop.home).appending(path: "two.png"), scale: 0.2)
                try desktop.launch(Self.command)
                let field = desktop.search("screenshots")
                try field.requireText("")
                try #require(desktop.app.staticTexts["two.png"].waitForExistence(timeout: 20))
                @MainActor func preview(_ name: String) -> XCUIElement {
                    desktop.app.windows["Quick Look"].staticTexts[name]
                }

                desktop.app.typeText(" ")
                try preview("two.png").requireVisible()
                desktop.app.typeKey(.rightArrow, modifierFlags: [])
                try preview("one.png").requireVisible()
                desktop.app.typeText(" ")
                try preview("one.png").requireGone()
                try field.requireText("")

                desktop.app.typeText(" ")
                try preview("one.png").requireVisible()
                desktop.app.staticTexts["two.png"].firstMatch.click()
                try preview("two.png").requireVisible()
                desktop.key(.escape)
                try preview("two.png").requireGone()
                try field.requireText("")

                desktop.app.typeText("invoice")
                try field.requireText("invoice")
                desktop.app.typeText(" 8080")
                try field.requireText("invoice 8080")
                try preview("one.png").requireGone()
            }
        }

        @Test("E37: what is typed as the preview closes reaches the search field")
        func typedAsThePreviewCloses() async throws {
            try await EndToEnd.run(.expanded, saved: { preferences(in: $0, isOn: true) }) { desktop in
                try draw("Invoice 8080", to: folder(in: desktop.home).appending(path: "one.png"), scale: 0.2)
                try desktop.launch(Self.command)
                let field = desktop.search("screenshots")
                try field.requireText("")
                try #require(desktop.app.staticTexts["one.png"].waitForExistence(timeout: 20))
                let preview = desktop.app.windows["Quick Look"].staticTexts["one.png"]

                desktop.app.typeText(" ")
                try preview.requireVisible()
                desktop.app.typeText("z")
                try field.requireText("")
                try preview.requireVisible()
                for (closing, typed) in [("\u{1b}", "invoice"), (" ", "one")] {
                    // One call: XCUITest waits for the app to rest between two, which leaves out ⌘Y.
                    desktop.app.typeText(closing + typed)
                    try field.requireText(typed)
                    try preview.requireGone()
                    desktop.app.typeKey("a", modifierFlags: .command)
                    desktop.app.typeKey(.delete, modifierFlags: [])
                    try field.requireText("")
                    desktop.app.typeText(" ")
                    try preview.requireVisible()
                }
            }
        }

        @Test("E18: turned off, the command is not found", arguments: Launch.palettes)
        func commandLeavesWithTheFeature(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, saved: { preferences(in: $0, isOn: true) }) { desktop in
                try desktop.find(Self.command)

                try #require(EndToEnd.save(preferences(in: desktop.home, isOn: false)))
                try desktop.relaunch()
                desktop.app.typeText(Self.command)
                try desktop.search().requireText(Self.command)
                try desktop.app.staticTexts[Self.command].requireGone()
            }
        }

        private func folder(in home: URL) -> URL { home.appending(path: "Shots") }

        private func preferences(in home: URL, isOn: Bool) -> [String: Any] {
            ["screenshotsEnabled": isOn, "screenshotFolders": [folder(in: home).path]]
        }

        /// Black text on white, large enough that nothing but the lookup is on trial.
        private func draw(_ text: String, to file: URL, scale: CGFloat = 1) throws {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int(1200 * scale), pixelsHigh: Int(400 * scale),
                    bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSAffineTransform(transform: AffineTransform(scale: scale)).concat()
            NSColor.white.setFill()
            NSRect(x: 0, y: 0, width: 1200, height: 400).fill()
            (text as NSString).draw(
                at: NSPoint(x: 80, y: 130),
                withAttributes: [.font: NSFont.systemFont(ofSize: 120), .foregroundColor: NSColor.black])
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: file)
        }
    }
}
