import AppKit
import Testing

@testable import Bellpull

extension SystemActionsSuite {
    @MainActor @Suite
    struct RestartFrontmostTests {
        private final class App: RestartableApplication {
            var bundleIdentifier: String? = "example.editor"
            var bundleURL: URL? = URL(fileURLWithPath: "/Applications/Editor.app")
            var activationPolicy: NSApplication.ActivationPolicy = .regular
            var isTerminated = false
            var requests = 0
            var accepts = true
            var onRequest: () -> Void = {}

            func terminate() -> Bool {
                requests += 1
                onRequest()
                return accepts
            }
        }

        // E1
        @Test func restartHasAnAvailableSystemSymbol() {
            let symbol = SystemActionCatalog.action(id: .restartFrontmostApp).sfSymbol
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil)
        }

        // E2
        @Test func repeatedRestartIsIgnoredUntilTheOperationCompletes() async {
            let restart = SystemActionCoordinator.FrontmostRestart()
            var starts = 0
            let first = restart.start {
                starts += 1
                let duplicate = restart.start { starts += 1 }
                #expect(duplicate == nil)
                await duplicate?.value
            }
            await first?.value
            #expect(starts == 1)
            await restart.start { starts += 1 }?.value
            #expect(starts == 2)
        }

        // E2
        @Test func waitsForTheCapturedProcessBeforeOpeningItsOriginalURLOnce() async {
            let app = App()
            let original = URL(fileURLWithPath: "/Applications/Editor.app")
            var opened: [URL] = []
            app.onRequest = {
                Task { @MainActor in
                    app.bundleURL = nil
                    app.isTerminated = true
                }
            }
            await AppLauncher.restartFrontmost(app) { url, configuration in
                #expect(configuration.createsNewApplicationInstance)
                #expect(app.isTerminated)
                opened.append(url)
            }
            app.onRequest = {}
            #expect(app.requests == 1)
            #expect(opened == [original])
        }

        // E3
        @Test(arguments: ["refused", "pending", "cancelled", "expired"])
        func unfinishedOrCancelledQuitDoesNotReopen(reason: String) async {
            let app = App()
            app.accepts = reason != "refused"
            app.onRequest = {
                if reason == "expired" || reason == "refused" { app.isTerminated = true }
                if reason == "cancelled" {
                    withUnsafeCurrentTask { $0?.cancel() }
                    app.isTerminated = true
                }
            }
            let grace: Duration = reason == "cancelled" || reason == "refused" ? .seconds(5) : .zero
            let task = Task {
                await AppLauncher.restartFrontmost(app, grace: grace) { _, _ in
                    Issue.record("Unexpected relaunch")
                }
            }
            await task.value
            app.onRequest = {}
            #expect(app.requests == 1)
        }

        // E4
        @Test(arguments: ["missing", "finder", "own", "accessory", "exited", "noID", "noURL"])
        func ineligibleTargetIsLeftAlone(reason: String) async {
            let app = App()
            switch reason {
            case "finder": app.bundleIdentifier = "com.apple.finder"
            case "own": app.bundleIdentifier = Bundle.main.bundleIdentifier
            case "accessory": app.activationPolicy = .accessory
            case "exited": app.isTerminated = true
            case "noID": app.bundleIdentifier = nil
            case "noURL": app.bundleURL = nil
            default: break
            }
            await AppLauncher.restartFrontmost(reason == "missing" ? nil : app, grace: .zero) { _, _ in
                Issue.record("Unexpected relaunch")
            }
            #expect(app.requests == 0)
        }
    }
}
