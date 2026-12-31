import AppKit
import Testing

@testable import Tinycast

/// Running apps with no window to switch to. The example numbers are the design's.
@MainActor
@Suite("Window Switcher Windowless Apps")
struct WindowSwitchWindowlessTests {
    private typealias AppWindows = WindowSwitchSweep.AppWindows

    @Test("E1: an app with no window to switch to is one row named after it")
    func windowlessApp() throws {
        let snapshot = sweep([])
        let entry = try #require(snapshot.entries.first)
        #expect(snapshot.entries.count == 1)
        #expect(entry.isWindowless && !entry.isMinimized)
        #expect(entry.displayTitle == NSRunningApplication.current.localizedName)
        #expect(snapshot.elements[entry.handle]?.app == .current)
    }

    @Test("E2: an app with windows gets a row for each and none for itself")
    func appWithWindows() {
        let entries = sweep([window("A"), window("B", minimized: true)]).entries
        #expect(entries.map(\.title) == ["A", "B"])
        #expect(entries.map(\.isMinimized) == [false, true])
        #expect(entries.allSatisfy { !$0.isWindowless })
    }

    @Test("E3: an app that can't be read is not called windowless")
    func unreadableApp() {
        let snapshot = WindowSwitchSweep.snapshot(of: [.current], ranks: [:]) { _ in nil }
        #expect(snapshot.entries.isEmpty && snapshot.elements.isEmpty)
    }

    @Test("E3: nor is an app whose windows stopped answering")
    func unresponsiveApp() {
        #expect(sweep([], isUnresponsive: true).entries.isEmpty)
        #expect(sweep([window("A")], isUnresponsive: true).entries.map(\.title) == ["A"])
    }

    @Test("E4: a hidden app's window counts by its minimize button", arguments: [true, false])
    func hiddenApp(canMinimize: Bool) {
        #expect(
            WindowSwitchPolicy.isSwitchable(
                isStandardWindow: false, isMinimized: false, isAppHidden: true,
                canMinimize: canMinimize) == canMinimize)
    }

    @Test("E5: windowless apps follow every window, minimized ones included")
    func order() {
        let entries = [
            entry(0, app: "Gather", windowless: true, rank: 0), entry(1, app: "Mail", minimized: true),
            entry(2, app: "Zed", rank: 5), entry(3, app: "Finder", windowless: true)
        ]
        #expect(WindowSwitchOrder.sorted(entries).map(\.handle) == [2, 1, 0, 3])
        #expect(WindowSwitchOrder.sorted(entries.reversed()).map(\.handle) == [2, 1, 0, 3])
        #expect(WindowSwitchQuery.rank(entries, for: "gather").map(\.handle) == [0])
    }

    @Test("E6: a windowless app is reopened, and a window is raised")
    func bringingForward() throws {
        var calls: [String] = []
        let controls = WindowSwitchControls(
            pressClose: { _ in false }, closeProgress: { _ in .open }, isFullScreen: { _ in nil },
            requestFullScreen: { _, _ in false },
            raise: { calls.append("raise minimized=\($1)") }, reopen: { _ in calls.append("reopen") })
        let element = try #require(sweep([]).elements[0])
        controls.bringForward(element, for: entry(0, windowless: true))
        #expect(calls == ["reopen"])
        controls.bringForward(element, for: entry(0))
        controls.bringForward(element, for: entry(0, minimized: true))
        #expect(calls == ["reopen", "raise minimized=false", "raise minimized=true"])
    }

    @Test("E7: the row leaves when its app quits")
    func quitting() {
        let session = WindowSwitchSession()
        session.present(sweep([]))
        #expect(session.filtered.count == 1)
        session.removeWindows(of: NSRunningApplication.current.processIdentifier)
        #expect(session.filtered.isEmpty)
    }

    @Test("E8: a windowless app offers no window action, and their shortcuts do nothing")
    func windowActions() throws {
        var calls: [String] = []
        let session = WindowSwitchSession()
        session.present(sweep([]))
        let palette = PaletteState()
        let actions = WindowSwitchActions(
            session: session, palette: palette,
            controls: WindowSwitchControls(
                pressClose: { _ in calls.append("close"); return true },
                closeProgress: { _ in calls.append("progress"); return .closed },
                isFullScreen: { _ in calls.append("read"); return false },
                requestFullScreen: { _, _ in calls.append("fullscreen"); return true }),
            resolve: { session.element(for: $0.handle) }, switchTo: { _ in calls.append("switch") },
            showFailure: { calls.append($0) })
        let entry = try #require(session.filtered.first)
        #expect(!entry.isOnDesktop)
        #expect(actions.menuItems(for: entry).isEmpty)
        actions.close(entry)
        actions.toggleFullScreen(entry)
        #expect(calls.isEmpty)
        #expect(session.filtered == [entry])
    }

    private func sweep(
        _ windows: [AppWindows.Window], isUnresponsive: Bool = false
    ) -> WindowSwitchSweep.Snapshot {
        let element = AXUIElementCreateApplication(1)
        return WindowSwitchSweep.snapshot(of: [.current], ranks: [:]) { _ in
            AppWindows(
                application: element, windows: windows, isUnresponsive: isUnresponsive)
        }
    }

    private func window(_ title: String, minimized: Bool = false) -> AppWindows.Window {
        .init(element: AXUIElementCreateApplication(2), title: title, isMinimized: minimized)
    }

    private func entry(
        _ handle: Int, app: String = "App", minimized: Bool = false, windowless: Bool = false,
        rank: Int = .max
    ) -> WindowSwitchEntry {
        WindowSwitchEntry(
            handle: handle, appName: app, bundleID: "com.example.app", iconURL: nil, iconStamp: 0,
            title: windowless ? "" : "Window", isMinimized: minimized, appRank: rank,
            isWindowless: windowless)
    }
}
