import Foundation
import Testing
import XCUIAutomation

extension DesktopTests {
    @MainActor
    @Suite("BellpullKit")
    struct HelloWorldTests {
        @Test(arguments: Launch.palettes)
        func greetingChangesOnReturnE1(_ layout: Launch) async throws {
            try await checkGreeting(layout, language: "en", name: "Hello World",
                first: "Hello, World!", second: "Hello, Bellpull!")
        }

        @Test(arguments: Launch.palettes)
        func traditionalChineseGreetingE1(_ layout: Launch) async throws {
            try await checkGreeting(layout, language: "zh-Hant", name: "哈囉世界",
                first: "哈囉，世界！", second: "哈囉，Bellpull！")
        }

        private func checkGreeting(
            _ layout: Launch, language: String, name: String, first: String, second: String
        ) async throws {
            let root = URL(filePath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let executable = root.appending(path: ".build/debug/BellpullHello")
            try await EndToEnd.run(layout, helloExecutable: executable, language: language) { desktop in
                try #require(FileManager.default.isExecutableFile(atPath: executable.path))
                desktop.app.typeText("hello world")
                try desktop.app.staticTexts[name].requireVisible()
                desktop.key(.return)
                try desktop.app.staticTexts[first].requireVisible()
                desktop.key(.return)
                try desktop.app.staticTexts[second].requireVisible()
                desktop.key(.escape)
                try desktop.app.staticTexts[second].requireGone()
            }
        }

        @Test(arguments: Launch.palettes)
        func quittingAppStopsUnresponsiveChildR4(_ layout: Launch) async throws {
            // macOS will not execute a script written by the sandboxed test runner.
            let executable = URL(filePath: #filePath)
                .appending(path: "../../Fixtures/hello-stub.sh").standardizedFileURL
            try await EndToEnd.run(layout, helloExecutable: executable) { desktop in
                desktop.app.typeText("hello world")
                try desktop.app.staticTexts["Hello World"].requireVisible()
                desktop.key(.return)
                let row = desktop.app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'PID '")).firstMatch
                try row.requireVisible()
                let text = try #require(row.value as? String)
                let child = try #require(pid_t(text.dropFirst(4)))
                try #require(child > 1 && kill(child, 0) == 0)
                try desktop.app.buttons["palette.menu"].clickWhenReady()
                try desktop.button(startingWith: "Quit ").clickWhenReady()
                try #require(desktop.app.wait(for: .notRunning, timeout: 8))
                let limit = ContinuousClock.now + .seconds(2)
                while kill(child, 0) == 0, ContinuousClock.now < limit {
                    try await Task.sleep(for: .milliseconds(20))
                }
                #expect(kill(child, 0) == -1 && errno == ESRCH)
            }
        }

        @Test(arguments: Launch.palettes)
        func unexpectedExitReturnsToSearchE3(_ layout: Launch) async throws {
            try await EndToEnd.run(layout, helloExecutable: URL(filePath: "/usr/bin/false")) { desktop in
                desktop.app.typeText("hello world")
                try desktop.app.staticTexts["Hello World"].requireVisible()
                desktop.key(.return)
                try desktop.app.staticTexts["Couldn’t Run Hello World"].requireVisible()
                desktop.key(.escape)
                try desktop.search().requireText("")
                desktop.app.typeText("1+2")
                try desktop.search().requireText("1+2")
                try desktop.app.staticTexts["3"].requireVisible()
            }
        }
    }
}
