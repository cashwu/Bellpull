import Foundation
import Testing

@testable import Bellpull

@MainActor
struct RaycastExtensionRefreshTests {
    static func expect(
        _ condition: Bool, _ label: String, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(condition, "\(label)", sourceLocation: sourceLocation)
    }

    static func command(json: [String: Any]) -> RaycastExtensionCommand? {
        RaycastExtensionCommand(json: json)
    }

    static func baseJSON(interval: Any?) -> [String: Any] {
        var json: [String: Any] = [
            "name": "status", "title": "Status", "mode": "no-view"
        ]
        if let interval { json["interval"] = interval }
        return json
    }

    // MARK: - Interval parsing

    @Test static func parseAcceptsAllUnits() {
        expect(RaycastExtensionRefreshPolicy.parse("90s") == 90, "seconds parse")
        expect(RaycastExtensionRefreshPolicy.parse("1m") == 60, "minutes parse")
        expect(RaycastExtensionRefreshPolicy.parse("12h") == 12 * 3600, "hours parse")
        expect(RaycastExtensionRefreshPolicy.parse("1d") == 86400, "days parse")
    }

    @Test static func parseClampsToTheFloor() {
        expect(RaycastExtensionRefreshPolicy.parse("10s") == 60, "a 10s manifest clamps to a minute")
        expect(RaycastExtensionRefreshPolicy.parse("30s") == 60, "a 30s manifest clamps to a minute")
    }

    @Test static func parseRejectsGarbage() {
        expect(RaycastExtensionRefreshPolicy.parse(nil) == nil, "a missing interval is no schedule")
        expect(RaycastExtensionRefreshPolicy.parse("soon") == nil, "words are rejected")
        expect(RaycastExtensionRefreshPolicy.parse("1w") == nil, "weeks are rejected")
        expect(RaycastExtensionRefreshPolicy.parse("m") == nil, "a bare unit is rejected")
        expect(RaycastExtensionRefreshPolicy.parse("0m") == nil, "zero is rejected")
        expect(RaycastExtensionRefreshPolicy.parse("-5m") == nil, "negatives are rejected")
    }

    @Test static func manifestCarriesTheInterval() {
        let parsed = command(json: baseJSON(interval: "1m"))
        expect(parsed?.interval == 60, "the manifest interval parses")
        expect(parsed?.intervalRaw == "1m", "the raw text survives for Settings")
        expect(command(json: baseJSON(interval: nil))?.interval == nil, "no key means no schedule")
        expect(
            command(json: baseJSON(interval: "weekly"))?.interval == nil,
            "garbage means no schedule, not a crash")
        let frequent = baseJSON(interval: "10s")
        expect(command(json: frequent)?.interval == 60, "no-view manifests keep the minute floor")
        var menu = frequent
        menu["mode"] = "menu-bar"
        expect(command(json: menu)?.interval == 10, "menu-bar manifests keep the ten-second floor")
        expect(command(json: menu)?.intervalRaw == "10s", "menu-bar Settings retain the requested interval")
    }

    // MARK: - Schedulability

    @Test static func onlyNoViewSchedules() {
        expect(
            RaycastExtensionRefreshPolicy.isSchedulable(mode: .noView, interval: 60),
            "no-view with an interval schedules")
        expect(
            !RaycastExtensionRefreshPolicy.isSchedulable(mode: .noView, interval: nil),
            "no-view without an interval never wakes the loop")
        expect(
            !RaycastExtensionRefreshPolicy.isSchedulable(mode: .view, interval: 60),
            "a view interval never schedules")
        expect(
            !RaycastExtensionRefreshPolicy.isSchedulable(mode: .menuBar, interval: 60),
            "the no-view scheduler excludes menu-bar commands")
    }

    // MARK: - Due dates and backoff

    @Test static func firstRunIsImmediatelyDue() {
        let now = Date()
        let due = RaycastExtensionRefreshPolicy.nextDue(
            lastRun: nil, now: now, interval: 60, consecutiveFailures: 0, entryID: "raycast-extension:a/b")
        expect(due == now, "a command that never ran is due now")
    }

    @Test static func dueFollowsTheInterval() {
        let now = Date()
        let lastRun = now.addingTimeInterval(-120)
        let due = RaycastExtensionRefreshPolicy.nextDue(
            lastRun: lastRun, now: now, interval: 60, consecutiveFailures: 0,
            entryID: "raycast-extension:a/b")
        expect(
            due.timeIntervalSince(lastRun) >= 60 && due.timeIntervalSince(lastRun) <= 66,
            "due is one interval past the run, plus phase")
    }

    @Test static func failuresBackOffExponentially() {
        expect(
            RaycastExtensionRefreshPolicy.effectiveInterval(60, consecutiveFailures: 0) == 60,
            "no failures means the bare interval")
        expect(
            RaycastExtensionRefreshPolicy.effectiveInterval(60, consecutiveFailures: 3) == 480,
            "three failures octuple the wait")
        expect(
            RaycastExtensionRefreshPolicy.effectiveInterval(60, consecutiveFailures: 99)
                == RaycastExtensionRefreshPolicy.maximumInterval,
            "backoff caps at a day")
    }

    @Test static func jitterIsStableAndBounded() {
        let first = RaycastExtensionRefreshPolicy.jitter(entryID: "raycast-extension:coffee/status", interval: 60)
        let second = RaycastExtensionRefreshPolicy.jitter(entryID: "raycast-extension:coffee/status", interval: 60)
        expect(first == second, "the phase is stable across launches")
        expect(first >= 0 && first < 6, "a minute interval phases within six seconds")
        let hourly = RaycastExtensionRefreshPolicy.jitter(entryID: "raycast-extension:coffee/status", interval: 3600)
        expect(hourly >= 0 && hourly <= 300, "the phase caps at five minutes")
    }

    @Test static func timeoutStaysInsideTheInterval() {
        let minute = RaycastExtensionRefreshPolicy.timeout(interval: 60)
        expect(minute <= 60, "a hung minute command dies before its successor is due")
        expect(minute >= 15, "even a tight command gets fifteen seconds")
        expect(RaycastExtensionRefreshPolicy.timeout(interval: 3600) == 120, "long intervals cap the wait")
    }

    // MARK: - Subtitles and launch types

    @Test static func overrideWinsOverManifest() {
        expect(
            RaycastExtensionRefreshPolicy.displaySubtitle(
                manifest: "Coffee", override: "✔ Caffeinated", ownerTitle: "Coffee")
                == "✔ Caffeinated",
            "the live subtitle wins")
        expect(
            RaycastExtensionRefreshPolicy.displaySubtitle(
                manifest: "Coffee", override: nil, ownerTitle: "Something Else") == "Coffee",
            "clearing falls back to the manifest")
    }

    @Test static func ownerRestatementIsDropped() {
        expect(
            RaycastExtensionRefreshPolicy.displaySubtitle(
                manifest: "Coffee", override: nil, ownerTitle: "Coffee") == nil,
            "a subtitle restating the extension is dropped")
        expect(
            RaycastExtensionRefreshPolicy.displaySubtitle(
                manifest: "coffee", override: nil, ownerTitle: "Coffee") == nil,
            "the comparison ignores case")
        expect(
            RaycastExtensionRefreshPolicy.displaySubtitle(manifest: nil, override: nil, ownerTitle: "Coffee")
                == nil,
            "no subtitle stays no subtitle")
    }

    @Test static func indicatorNamesTheState() {
        expect(
            RaycastExtensionRefreshPolicy.indicator(
                schedulable: false, backgroundEnabled: false, lastError: nil) == nil,
            "an unschedulable command shows nothing")
        expect(
            RaycastExtensionRefreshPolicy.indicator(
                schedulable: true, backgroundEnabled: true, lastError: nil) == .active,
            "an enabled schedule shows the active dot")
        expect(
            RaycastExtensionRefreshPolicy.indicator(
                schedulable: true, backgroundEnabled: false, lastError: nil) == .idle,
            "a switched-off schedule shows the dimmed dot")
        expect(
            RaycastExtensionRefreshPolicy.indicator(
                schedulable: true, backgroundEnabled: true, lastError: "Timed out.")
                == .failed("Timed out."),
            "an error replaces the dot until the next success")
        expect(
            RaycastExtensionRefreshPolicy.indicator(
                schedulable: true, backgroundEnabled: true,
                lastError: "TypeError: x\n    at foo\n    at bar") == .failed("TypeError: x"),
            "a JS stack is cut to its headline before it reaches the row")
    }

    @Test static func launchTypesMatchTheJSContract() {
        expect(
            RaycastExtensionLaunchType.background.rawValue == "background",
            "background matches @raycast/api LaunchType.Background")
        expect(
            RaycastExtensionLaunchType.userInitiated.rawValue == "userInitiated",
            "userInitiated matches LaunchType.UserInitiated")
    }

    @Test static func refreshNowExplainsARefusal() {
        let mine = "raycast-extension:coffee/status"
        expect(
            RaycastExtensionRefreshPolicy.refreshNowRefusal(
                foregroundRunning: false, refreshingCommand: nil, command: mine) == nil,
            "an idle runtime refreshes now")
        expect(
            RaycastExtensionRefreshPolicy.refreshNowRefusal(
                foregroundRunning: false, refreshingCommand: mine, command: mine)
                == "Already refreshing.",
            "the same command mid-refresh says so")
        expect(
            RaycastExtensionRefreshPolicy.refreshNowRefusal(
                foregroundRunning: false, refreshingCommand: "raycast-extension:other/tick", command: mine)
                != nil,
            "another command's tick refuses with a reason")
        expect(
            RaycastExtensionRefreshPolicy.refreshNowRefusal(
                foregroundRunning: true, refreshingCommand: nil, command: mine) != nil,
            "an open foreground command refuses with a reason")
    }
}
