import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    struct UUIDGeneratorDesktopTests: DrivesSettings {
        @Test(arguments: Launch.palettes)
        func approvalAndLegacyHistoryWithoutRaycastR8R10(_ layout: Launch) async throws {
            let name = "View History"
            let old = "2ed6657d-e927-568b-95e1-2665a8aea6a2"
            let latest = "0195b514-74a3-7250-b9bb-70e07500ed8b"
            try await EndToEnd.run(layout, saved: { _ in ["AppleLanguages": ["en"], "raycastExtensionsEnabled": false] },
                prepare: { support in
                    let dir = support.appending(path: "raycast-extension-data")
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let rows = [old, latest].map { ["uuid": $0, "type": "uuidV5", "timestamp": "2026-01-01T00:00:00.000Z"] }
                    let json = String(decoding: try JSONSerialization.data(withJSONObject: rows), as: UTF8.self)
                    let store = ["localStorage": ["uuidHistory": ["string": ["_0": json]]]]
                    try JSONSerialization.data(withJSONObject: store).write(to: dir.appending(path: "uuid-generator.json"))
                }
            ) { desktop in
                try await closingSettings(in: desktop) { desktop in
                    let main = try #require(instances.first)
                    let app = desktop.app
                    for approve in [true, false] {
                        try await open("settings/native-extensions")
                        try await drive(app, notBeing: main, showing: "Bellpull Native Extensions")
                        if approve {
                            try app.buttons["Approve UUID Generator…"].clickWhenReady()
                            try app.buttons["Approve UUID Generator"].clickWhenReady()
                            try app.buttons["Revoke UUID Generator"].requireVisible()
                        } else {
                            try app.buttons["Revoke UUID Generator"].clickWhenReady()
                            try app.buttons["Approve UUID Generator…"].requireVisible()
                        }
                        try await open("search")
                        try await drive(app, being: main, showing: desktop.search())
                        try desktop.search().requireText("")
                        if approve {
                            try desktop.launch(name)
                            try app.staticTexts[latest].requireVisible()
                            try app.staticTexts[old].requireVisible()
                            app.typeKey("x", modifierFlags: .control)
                            try app.staticTexts[latest].requireGone()
                            try app.staticTexts[old].requireVisible()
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
