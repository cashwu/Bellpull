import AppKit
import Testing

@testable import Bellpull

/// Closing and fullscreening a listed window. The example numbers are the design's.
@MainActor
@Suite("Window Switcher Actions")
struct WindowSwitchActionsTests {
    @Test("E1: both actions are offered, but a minimized window has nothing to fullscreen")
    func menu() {
        let desk = Desk(["A", "B"], minimized: ["B"])
        #expect(desk.menu("A") == ["Toggle Fullscreen ⌃⇧F", "Close Window ⌃⇧W"])
        #expect(desk.menu("B") == ["Close Window ⌃⇧W"])
    }

    @Test("E1: the menu rows run the actions")
    func menuRowsAct() async throws {
        let desk = Desk(["A"])
        let items = desk.actions.menuItems(for: try desk.entry("A"))
        items[0].action()
        try await desk.wait { desk.switched == ["A"] && !desk.session.isFollowing(0) }
        items[1].action()
        desk.outcome["A"] = .closed
        try await desk.wait { desk.rows.isEmpty }
        #expect(desk.requestedFullScreen == ["A true"])
        #expect(desk.pressed == ["A"])
    }

    @Test("E2: the row waits for the window to go, then the next one is selected")
    func closing() async throws {
        let desk = Desk(["A", "B", "C"], selecting: "B")
        try desk.close("B")
        try await desk.wait { desk.checks("B") > 2 }
        #expect(desk.rows == ["A", "B", "C"])
        desk.outcome["B"] = .closed
        try await desk.wait { desk.rows == ["A", "C"] }
        #expect(desk.selected == "C")
        #expect(desk.switched.isEmpty && desk.failures.isEmpty)
    }

    @Test("E2: a minimized window closes too")
    func closingMinimized() async throws {
        let desk = Desk(["A", "B"], minimized: ["B"], selecting: "B")
        try desk.close("B")
        desk.outcome["B"] = .closed
        try await desk.wait { desk.rows == ["A"] }
        #expect(desk.pressed == ["B"])
    }

    @Test("E3: closing the last row selects the new last one")
    func closingTheLastRow() async throws {
        let desk = Desk(["A", "B", "C"], selecting: "C")
        try desk.close("C")
        desk.outcome["C"] = .closed
        try await desk.wait { desk.rows == ["A", "B"] }
        #expect(desk.selected == "B")
        // Stepping with the shortcut reads the raw index, not the clamped one.
        #expect(desk.palette.selection == 1)
    }

    @Test("Only losing the selected row closes a menu opened on it")
    func selectedRowLeaving() async throws {
        let desk = Desk(["A", "B", "C"], selecting: "C")
        let token = desk.session.selectionLostToken
        try desk.close("A")
        desk.outcome["A"] = .closed
        try await desk.wait { desk.rows == ["B", "C"] }
        #expect(desk.session.selectionLostToken == token)
        try desk.close("C")
        desk.outcome["C"] = .closed
        try await desk.wait { desk.rows == ["B"] }
        #expect(desk.session.selectionLostToken != token)
    }

    @Test("So does losing the last row while the index still points past a shorter list")
    func selectedRowLeavingAShorterList() async throws {
        let desk = Desk(["A", "B", "C", "D", "E"], selecting: "E")
        desk.session.reset()
        desk.present(["A", "B", "C"])
        #expect(desk.selected == "C")
        let token = desk.session.selectionLostToken
        try desk.close("C")
        desk.outcome["C"] = .closed
        try await desk.wait { desk.rows == ["A", "B"] }
        #expect(desk.session.selectionLostToken != token)
        #expect(desk.palette.selection == 1)
    }

    @Test("E4: a row leaving above the selection does not move it to another window")
    func selectionFollowsItsWindow() async throws {
        let desk = Desk(["A", "B", "C", "D"], selecting: "A")
        try desk.close("A")
        desk.select("C")
        desk.outcome["A"] = .closed
        try await desk.wait { desk.rows == ["B", "C", "D"] }
        #expect(desk.selected == "C")
    }

    @Test("E4: a row leaving below the selection does not move it either")
    func selectionIgnoresLaterRows() async throws {
        let desk = Desk(["A", "B", "C"], selecting: "C")
        try desk.close("C")
        desk.select("B")
        desk.outcome["C"] = .closed
        try await desk.wait { desk.rows == ["A", "B"] }
        #expect(desk.selected == "B")
    }

    @Test("E5: a window already closing is pressed once, while another can close beside it")
    func closingTwice() async throws {
        let desk = Desk(["A", "B", "C"], selecting: "A")
        try desk.close("A")
        try desk.close("A")
        try desk.close("B")
        #expect(desk.pressed == ["A", "B"])
        desk.outcome["A"] = .closed
        try await desk.wait { desk.rows == ["B", "C"] }
        desk.outcome["B"] = .closed
        try await desk.wait { desk.rows == ["C"] }
    }

    @Test("E6: a window that asks a question is switched to, and keeps its row")
    func askingToSave() async throws {
        let desk = Desk(["A", "B"], selecting: "A")
        try desk.close("A")
        desk.outcome["A"] = .asking
        try await desk.wait { !desk.switched.isEmpty }
        #expect(desk.switched == ["A"])
        #expect(desk.rows == ["A", "B"])
        #expect(desk.failures.isEmpty)
    }

    @Test("E7: a window that neither goes nor asks is reported and can be closed again")
    func neverClosing() async throws {
        let desk = Desk(["A", "B"], timeout: .milliseconds(20))
        try desk.close("A")
        try await desk.wait { !desk.failures.isEmpty }
        #expect(desk.failures == ["“A” is still open"])
        #expect(desk.rows == ["A", "B"])
        #expect(desk.switched.isEmpty)
        try await desk.wait { !desk.session.isFollowing(0) }
        try desk.close("A")
        #expect(desk.pressed == ["A", "A"])
    }

    @Test("E8: a window without a close button is reported at once")
    func noCloseButton() throws {
        let desk = Desk(["A", "B"])
        desk.canClose = false
        try desk.close("A")
        #expect(desk.failures == ["Couldn’t close “A”"])
        #expect(desk.rows == ["A", "B"])
        #expect(!desk.session.isFollowing(0))
    }

    @Test("E9: a window closed elsewhere just leaves the list")
    func alreadyGone() throws {
        let desk = Desk(["A", "B"])
        desk.outcome["A"] = .closed
        // The app may be gone with it, which must not be reported either.
        desk.resolves = false
        try desk.close("A")
        #expect(desk.rows == ["B"])
        #expect(desk.pressed.isEmpty && desk.failures.isEmpty)
    }

    @Test("E10: fullscreen is entered or left, then the window comes forward", arguments: [false, true])
    func fullScreen(_ isFullScreen: Bool) async throws {
        let desk = Desk(["A", "B"])
        desk.isFullScreen = isFullScreen
        try desk.toggleFullScreen("B")
        try await desk.wait { !desk.switched.isEmpty }
        #expect(desk.requestedFullScreen == ["B \(!isFullScreen)"])
        #expect(desk.switched == ["B"])
        #expect(desk.failures.isEmpty)
    }

    @Test("E10: a window that is slow to change is waited for")
    func lateFullScreen() async throws {
        let desk = Desk(["A"])
        desk.appliesFullScreen = false
        try desk.toggleFullScreen("A")
        #expect(desk.switched.isEmpty)
        desk.isFullScreen = true
        try await desk.wait { desk.switched == ["A"] }
        #expect(desk.failures.isEmpty)
    }

    @Test("E11: a window that can't fullscreen is reported and not switched to")
    func unsupportedFullScreen() throws {
        let desk = Desk(["A"])
        desk.supportsFullScreen = false
        try desk.toggleFullScreen("A")
        #expect(desk.failures == ["Couldn’t toggle fullscreen for “A”"])
        #expect(desk.switched.isEmpty)
    }

    @Test(
        "E11: so is one that takes the request and never changes", arguments: [false, true])
    func refusedFullScreen(_ isFullScreen: Bool) async throws {
        let desk = Desk(["A"], timeout: .milliseconds(20))
        desk.isFullScreen = isFullScreen
        desk.appliesFullScreen = false
        try desk.toggleFullScreen("A")
        try await desk.wait { !desk.failures.isEmpty }
        #expect(desk.failures == ["Couldn’t toggle fullscreen for “A”"])
        #expect(desk.switched.isEmpty)
    }

    @Test("E11: an unanswered read never counts as having left fullscreen")
    func unansweredFullScreen() async throws {
        let desk = Desk(["A"], timeout: .milliseconds(20))
        desk.isFullScreen = true
        desk.appliesFullScreen = false
        try desk.toggleFullScreen("A")
        desk.isFullScreen = nil
        try await desk.wait { !desk.failures.isEmpty || !desk.switched.isEmpty }
        #expect(desk.switched.isEmpty)
    }

    @Test("E11: a window whose state can't be read is reported, not guessed at")
    func unreadableFullScreen() throws {
        let desk = Desk(["A"])
        desk.isFullScreen = nil
        try desk.toggleFullScreen("A")
        #expect(desk.requestedFullScreen.isEmpty)
        #expect(desk.failures == ["Couldn’t toggle fullscreen for “A”"])
    }

    @Test("E12: the chord does nothing on a minimized window")
    func minimizedFullScreen() throws {
        let desk = Desk(["A"], minimized: ["A"])
        try desk.toggleFullScreen("A")
        #expect(desk.requestedFullScreen.isEmpty)
        #expect(desk.switched.isEmpty && desk.failures.isEmpty)
    }

    @Test("E13: hiding the palette ends the wait")
    func hiding() async throws {
        let desk = Desk(["A", "B"])
        try desk.close("A")
        try await desk.wait { desk.checks("A") > 1 }
        desk.session.reset()
        desk.outcome["A"] = .asking
        let checks = desk.checks("A")
        try await Task.sleep(for: .milliseconds(50))
        #expect(desk.checks("A") == checks)
        #expect(desk.switched.isEmpty && desk.failures.isEmpty)
    }

    @Test("E13: a new list is not touched by the last one's wait")
    func presentingAgain() async throws {
        let desk = Desk(["A", "B"])
        try desk.close("A")
        try await desk.wait { desk.checks("A") > 1 }
        desk.present(["C", "D"])
        #expect(!desk.session.isFollowing(0))
        desk.outcome["A"] = .asking
        let checks = desk.checks("A")
        try await Task.sleep(for: .milliseconds(50))
        #expect(desk.checks("A") == checks)
        #expect(desk.switched.isEmpty && desk.failures.isEmpty)
        #expect(desk.rows == ["C", "D"])
    }

    @Test("A row whose app is gone is left to the reporter")
    func unresolvedRow() throws {
        let desk = Desk(["A"])
        desk.resolves = false
        try desk.close("A")
        try desk.toggleFullScreen("A")
        #expect(desk.pressed.isEmpty && desk.requestedFullScreen.isEmpty)
    }

    @Test(arguments: [
        (true, false, false, WindowCloseProgress.open), (true, true, false, .asking),
        (true, false, true, .asking), (false, false, false, .closed), (false, false, true, .closed)
    ])
    func progress(_ listed: Bool, _ sheet: Bool, _ modal: Bool, _ expected: WindowCloseProgress) {
        #expect(
            WindowCloseProgress.resolve(isListed: listed, hasSheet: sheet, hasModalDialog: modal)
                == expected)
    }
}

/// A list of windows, titled by letter, whose answers the test decides.
@MainActor
private final class Desk {
    let session = WindowSwitchSession()
    let palette = PaletteState()
    private(set) var actions: WindowSwitchActions!

    var outcome: [String: WindowCloseProgress] = [:]
    var canClose = true
    var resolves = true
    /// Nil is a window that does not answer.
    var isFullScreen: Bool? = false
    var appliesFullScreen = true
    var supportsFullScreen = true
    private(set) var pressed: [String] = []
    private(set) var requestedFullScreen: [String] = []
    private(set) var switched: [String] = []
    private(set) var failures: [String] = []
    private var checked: [String: Int] = [:]

    init(
        _ titles: [String], minimized: Set<String> = [], selecting selected: String? = nil,
        timeout: Duration = .seconds(30)
    ) {
        palette.prepare(mode: .switchWindows)
        // Held strongly on purpose: a wait may outlast the test that began it.
        // The element carries no title, so its made-up pid is the title’s letter.
        let title: (WindowSwitchSweep.Element) -> String = { element in
            var pid: pid_t = 0
            AXUIElementGetPid(element.window, &pid)
            return String(UnicodeScalar(UInt8(pid)))
        }
        actions = WindowSwitchActions(
            session: session, palette: palette,
            controls: WindowSwitchControls(
                pressClose: { [self] in
                    guard canClose else { return false }
                    pressed.append(title($0))
                    return true
                },
                closeProgress: { [self] in
                    checked[title($0), default: 0] += 1
                    return outcome[title($0)] ?? .open
                },
                isFullScreen: { [self] _ in isFullScreen },
                requestFullScreen: { [self] in
                    requestedFullScreen.append("\(title($0)) \($1)")
                    if appliesFullScreen { isFullScreen = $1 }
                    return supportsFullScreen
                }),
            timing: .init(
                interval: .milliseconds(1), closeTimeout: timeout, fullScreenTimeout: timeout),
            resolve: { [self] in resolves ? session.element(for: $0.handle) : nil },
            switchTo: { [self] in switched.append($0.title) },
            showFailure: { [self] in failures.append($0) })
        present(titles, minimized: minimized)
        if let selected { select(selected) }
    }

    func present(_ titles: [String], minimized: Set<String> = []) {
        var entries: [WindowSwitchEntry] = []
        var elements: [Int: WindowSwitchSweep.Element] = [:]
        for (handle, title) in titles.enumerated() {
            entries.append(
                WindowSwitchEntry(
                    handle: handle, appName: "App", bundleID: "com.example.app", iconURL: nil,
                    iconStamp: 0, title: title, isMinimized: minimized.contains(title), appRank: 0))
            let window = AXUIElementCreateApplication(pid_t(title.utf8.first ?? 0))
            elements[handle] = .init(app: .current, application: window, window: window)
        }
        session.present(.init(entries: entries, elements: elements))
    }

    var rows: [String] { session.filtered.map(\.title) }
    var selected: String? {
        rows.isEmpty ? nil : rows[palette.clampedSelection(rowCount: rows.count)]
    }

    func checks(_ title: String) -> Int { checked[title] ?? 0 }
    func select(_ title: String) { palette.selection = rows.firstIndex(of: title) ?? 0 }
    func entry(_ title: String) throws -> WindowSwitchEntry {
        try #require(session.filtered.first { $0.title == title })
    }

    func close(_ title: String) throws { actions.close(try entry(title)) }
    func toggleFullScreen(_ title: String) throws { actions.toggleFullScreen(try entry(title)) }

    func menu(_ title: String) -> [String] {
        guard let entry = try? entry(title) else { return [] }
        return actions.menuItems(for: entry).map { "\($0.title) \($0.shortcut ?? "")" }
    }

    func wait(
        _ sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(condition(), sourceLocation: sourceLocation)
    }
}
