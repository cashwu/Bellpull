import AppKit
import CryptoKit
import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    struct NativePackageTests: DrivesSettings {
        @Test(arguments: Launch.palettes)
        func signedPackageRequiresApprovalE5(_ layout: Launch) async throws {
            let root = URL(filePath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let source = root.appending(path: "build/native/demo.bellpull")
            let generation = UUID().uuidString
            try await EndToEnd.run(layout, saved: { _ in ["AppleLanguages": ["en"]] }, prepare: { support in
                let folder = support.appending(path: "NativePackages")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let bytes = try Data(contentsOf: source)
                let executable = folder.appending(path: generation)
                // macOS quarantines executables written by the sandboxed UI test runner.
                // Reference the signed build product without copying or modifying it.
                try FileManager.default.createSymbolicLink(at: executable, withDestinationURL: source)
                let digest = Data(SHA256.hash(data: bytes)).base64EncodedString()
                let record: [String: Any] = [
                    "id": "demo", "generation": generation, "approved": false, "digest": digest
                ]
                try JSONSerialization.data(withJSONObject: [record]).write(to: folder.appending(path: "installed.json"))
            }) { desktop in
                try await closingSettings(in: desktop) { desktop in
                    let main = try #require(instances.first)
                    let app = desktop.app
                    @MainActor func text(_ value: String) -> XCUIElement {
                        app.staticTexts.matching(NSPredicate(format: "value == %@", value)).firstMatch
                    }
                    let hint = text("Approve in Bellpull Native Extensions settings first.")
                    // The runner sandbox denies process-info-listpids. Observe the session's live link.
                    let running = app.staticTexts["native.running"]
                    let idle = app.staticTexts["native.idle"]
                    @MainActor func denied() throws {
                        try hint.requireVisible()
                        try idle.requireVisible()
                        desktop.key(.return)
                        let deadline = ContinuousClock.now + .seconds(1)
                        while ContinuousClock.now < deadline {
                            try #require(!running.exists)
                            try #require(idle.exists)
                            try hint.requireVisible()
                        }
                    }
                    app.typeText("native demo")
                    try denied()
                    for approve in [true, false] {
                        try await open("settings/native-extensions")
                        try await drive(app, notBeing: main, showing: "Bellpull Native Extensions")
                        if approve {
                            try app.buttons["Approve…"].clickWhenReady()
                            try app.buttons["Approve"].clickWhenReady()
                            try app.buttons["Revoke"].requireVisible()
                        } else {
                            try app.buttons["Revoke"].clickWhenReady()
                            try app.buttons["Approve…"].requireVisible()
                        }
                        try await open("search")
                        try await drive(app, being: main, showing: desktop.search())
                        try desktop.search().requireText("")
                        app.typeText("native demo")
                        if approve {
                            try text("native demo").requireVisible()
                            desktop.key(.return)
                            try text("Hello, World!").requireVisible()
                            try running.requireVisible()
                            desktop.key(.return)
                            try text("Hello, Bellpull!").requireVisible()
                        } else {
                            try denied()
                        }
                    }
                }
            }
        }
    }
}
