import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    struct SafariDesktopTests: DrivesSettings {
        @Test(arguments: Launch.palettes)
        func approvalAndIsolatedBookmarksR18(_ layout: Launch) async throws {
            let name = "Search Bookmarks"
            try await EndToEnd.run(layout, saved: { _ in ["AppleLanguages": ["en"], "raycastExtensionsEnabled": false] },
                prepare: { support in
                    let dir = support.deletingLastPathComponent().deletingLastPathComponent().appending(path: "Safari")
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let leaves = ["Fixture Nebula", "Fixture Ocean"].map {
                        ["WebBookmarkType": "WebBookmarkTypeLeaf", "Title": $0, "URLString": "https://example.invalid"]
                    }
                    try PropertyListSerialization.data(fromPropertyList: ["Children": leaves], format: .binary, options: 0)
                        .write(to: dir.appending(path: "Bookmarks.plist"))
                }
            ) { desktop in
                try await closingSettings(in: desktop) { desktop in
                    let main = try #require(instances.first)
                    let app = desktop.app
                    for approve in [true, false] {
                        try await open("settings/native-extensions")
                        try await drive(app, notBeing: main, showing: "Bellpull Native Extensions")
                        if approve {
                            try app.buttons["Approve Safari…"].clickWhenReady()
                            try app.buttons["Approve Safari"].clickWhenReady()
                            try app.buttons["Revoke Safari"].requireVisible()
                        } else {
                            try app.buttons["Revoke Safari"].clickWhenReady()
                            try app.buttons["Approve Safari…"].requireVisible()
                        }
                        try await open("search")
                        try await drive(app, being: main, showing: desktop.search())
                        try desktop.search().requireText("")
                        if approve {
                            try desktop.launch(name)
                            try app.staticTexts["Fixture Nebula"].requireVisible()
                            try app.staticTexts["Fixture Ocean"].requireVisible()
                            app.typeText("nebula")
                            try app.staticTexts["Fixture Ocean"].requireGone()
                            try app.staticTexts["Fixture Nebula"].requireVisible()
                        } else {
                            app.typeText(name)
                            try desktop.search().requireText(name)
                            try app.staticTexts["Run Shell Command"].firstMatch.requireVisible()
                            try app.staticTexts[name].requireGone()
                        }
                    }
                }
            }
        }
    }
}
