import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    struct ImageModificationDesktopTests: DrivesSettings {
        @Test(arguments: Launch.palettes)
        func approvalAndSizeChoicesE18(_ layout: Launch) async throws {
            let name = "Create New Image"
            try await EndToEnd.run(layout, saved: { _ in ["AppleLanguages": ["en"], "raycastExtensionsEnabled": false] }
            ) { desktop in
                try await closingSettings(in: desktop) { desktop in
                    let main = try #require(instances.first)
                    let app = desktop.app
                    for approve in [true, false] {
                        try await open("settings/native-extensions")
                        try await drive(app, notBeing: main, showing: "Bellpull Native Extensions")
                        if approve {
                            try app.buttons["Approve Image Modification…"].clickWhenReady()
                            try app.buttons["Approve Image Modification"].clickWhenReady()
                            try app.buttons["Revoke Image Modification"].requireVisible()
                        } else {
                            try app.buttons["Revoke Image Modification"].clickWhenReady()
                            try app.buttons["Approve Image Modification…"].requireVisible()
                        }
                        try await open("search")
                        try await drive(app, being: main, showing: desktop.search())
                        try desktop.search().requireText("")
                        if approve {
                            try desktop.launch(name)
                            try app.staticTexts["1024 × 1024"].requireVisible()
                            app.typeText("1024")
                            try app.staticTexts["1024 × 1024"].requireVisible()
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
