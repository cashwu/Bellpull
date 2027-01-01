import AppKit
import Testing
import XCUIAutomation

/// For a suite that works the Settings window, which is a second process of the app under test.
@MainActor
protocol DrivesSettings {}

extension DrivesSettings {
    /// Settings outlives the main app for a moment, which would block the next launch.
    func closingSettings(in desktop: Desktop, after steps: @MainActor (Desktop) async throws -> Void) async throws {
        let main = try #require(instances.first)
        var failure: (any Error)?
        do { try await steps(desktop) } catch { failure = error }
        follow(main, in: desktop.app)
        desktop.app.terminate()
        try await waitFor { instances.isEmpty }
        if let failure { throw failure }
    }

    func drive(
        _ app: XCUIApplication, notBeing main: NSRunningApplication, showing window: String
    ) async throws {
        try await waitFor { instances.contains { $0 != main } }
        let settings = try #require(instances.first { $0 != main })
        try await drive(app, being: settings, showing: window)
    }

    /// Both processes share a bundle ID, and XCUITest has no public way to pick one of them: it
    /// follows one PID and state for the bundle, and goes back to the main app's by itself when
    /// focus moves. So this insists until the choice has held for a moment.
    func drive(
        _ app: XCUIApplication, being instance: NSRunningApplication, showing window: String
    ) async throws {
        try await drive(app, being: instance, showing: app.windows[window])
    }

    func drive(
        _ app: XCUIApplication, being instance: NSRunningApplication, showing element: XCUIElement
    ) async throws {
        var held = 0
        let deadline = ContinuousClock.now + .seconds(10)
        while held < 3, ContinuousClock.now < deadline {
            if app.value(forKey: "processID") as? Int32 != instance.processIdentifier {
                held = 0
            }
            follow(instance, in: app)
            held = element.exists ? held + 1 : 0
            try await Task.sleep(for: .milliseconds(200))
        }
        try #require(held == 3, "No \(element)")
    }

    func follow(_ instance: NSRunningApplication, in app: XCUIApplication) {
        app.setValue(instance.processIdentifier, forKey: "processID")
        app.setValue(XCUIApplication.State.runningForeground.rawValue, forKey: "state")
    }

    /// `Desktop.reopen` expects one process, and Settings' own is a second.
    func open(_ route: String) async throws {
        let url = try #require(URL(string: "bellpull-dev-e2e://\(route)"))
        let bundle = try #require(instances.first?.bundleURL)
        _ = try await NSWorkspace.shared.open(
            [url], withApplicationAt: bundle, configuration: NSWorkspace.OpenConfiguration())
    }

    var instances: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: EndToEnd.bundleID)
    }

    func waitFor(
        _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        try #require(condition(), sourceLocation: sourceLocation)
    }
}
