import Testing

@testable import Tinycast

@Suite("Update readiness")
struct UpdateReadinessTests {
    @Test func anIdleAppCanBeInterrupted() {
        #expect(UpdateReadiness.evaluate(UpdateActivity()) == nil)
    }

    private static let activities:
        [(WritableKeyPath<UpdateActivity, Bool> & Sendable, UpdateReadiness.Blocker)] = [
            (\.isPaletteVisible, .paletteOpen), (\.isShowingDialog, .dialogOpen),
            (\.isRecordingHotKey, .recordingHotKey), (\.isUninstalling, .uninstalling),
            (\.isExpandingSnippet, .expandingSnippet)
        ]

    @Test(arguments: activities)
    func aBusyAppReportsTheActivityBlockingInterruption(
        _ flag: WritableKeyPath<UpdateActivity, Bool> & Sendable, _ blocker: UpdateReadiness.Blocker
    ) {
        var activity = UpdateActivity()
        activity[keyPath: flag] = true
        #expect(UpdateReadiness.evaluate(activity) == blocker)
    }

    @Test func theMostCostlyInterruptionWinsWhenSeveralAreActive() {
        var activity = UpdateActivity()
        activity.isPaletteVisible = true
        activity.isShowingDialog = true
        activity.isExpandingSnippet = true
        #expect(UpdateReadiness.evaluate(activity) == .expandingSnippet)
    }
}
