import AppKit
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    struct SpeedtestDesktopTests: DrivesSettings {
        @Test(arguments: Launch.palettes)
        func approvalAndLegacyHistoryWithoutRaycastR14(_ layout: Launch) async throws {
            let name = "Speed Test History"
            let latency = 3.formatted(.number.precision(.fractionLength(1)))
            let old = "↓ 1 Mbps  ↑ 2 Mbps  ·  \(latency) ms"
            let latest = "↓ 2 Mbps  ↑ 2 Mbps  ·  \(latency) ms"
            try await EndToEnd.run(layout, saved: { _ in ["AppleLanguages": ["en"], "raycastExtensionsEnabled": false] },
                prepare: { support in
                    let dir = support.appending(path: "raycast-extension-data")
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    var data = [String: [String: [String: String]]]()
                    for i in 1...2 {
                        let json = #"{"id":"\#(i)","date":"2026-01-0\#(i)T00:00:00.000Z","download":\#(125000 * i),"upload":250000,"ping":3,"jitter":1,"packetLoss":0,"isp":"ISP","server":"Fixture"}"#
                        data["speedtest-history:\(i)"] = ["string": ["_0": json]]
                    }
                    let store = ["localStorage": data]
                    try JSONSerialization.data(withJSONObject: store).write(to: dir.appending(path: "speedtest.json"))
                }
            ) { desktop in
                try await closingSettings(in: desktop) { desktop in
                    let main = try #require(instances.first)
                    let app = desktop.app
                    for approve in [true, false] {
                        try await open("settings/native-extensions")
                        try await drive(app, notBeing: main, showing: "Bellpull Native Extensions")
                        if approve {
                            try app.buttons["Approve Speedtest…"].clickWhenReady()
                            try app.buttons["Approve Speedtest"].clickWhenReady()
                            try app.buttons["Revoke Speedtest"].requireVisible()
                        } else {
                            try app.buttons["Revoke Speedtest"].clickWhenReady()
                            try app.buttons["Approve Speedtest…"].requireVisible()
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
                            try await open("search")
                            try await drive(app, being: main, showing: desktop.search())
                            try desktop.launch("Test Internet Speed")
                            try app.staticTexts["Live speed tests are unavailable pending licensing review."].requireVisible()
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
