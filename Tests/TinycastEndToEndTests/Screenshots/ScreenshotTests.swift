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
        private func draw(_ text: String, to file: URL) throws {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 400, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSColor.white.setFill()
            NSRect(x: 0, y: 0, width: 1200, height: 400).fill()
            (text as NSString).draw(
                at: NSPoint(x: 80, y: 130),
                withAttributes: [.font: NSFont.systemFont(ofSize: 120), .foregroundColor: NSColor.black])
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: file)
        }
    }
}
