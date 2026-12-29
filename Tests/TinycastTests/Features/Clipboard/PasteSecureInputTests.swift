import AppKit
import Carbon.HIToolbox
import Testing

@testable import Tinycast

extension ClipboardSuite {
    @MainActor
    @Suite("Paste into Secure Input")
    struct PasteSecureInputTests {
        /// E1
        @Test(arguments: [true, false])
        func pasteReachesAPasswordFieldWhetherOrNotSecureInputIsOn(_ secure: Bool) {
            var sent: [CGEvent] = []
            var pids: [pid_t] = []
            let posted = Paster.postCommand(
                .paste, toPid: 42, secureInputEnabled: { secure },
                send: {
                    sent.append($0)
                    pids.append($1)
                })
            #expect(posted)
            #expect(sent.map(\.type) == [.keyDown, .keyUp])
            #expect(pids == [42, 42])
            #expect(
                sent.allSatisfy {
                    $0.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_V)
                        && $0.flags.contains(.maskCommand)
                })
        }

        /// E1: the check made before the target is activated, and again before the keystroke.
        @Test(arguments: [true, false], [true, false])
        func onlyTheAppsControlPermissionDecidesWhetherAPasteStarts(_ secure: Bool, _ permitted: Bool) {
            let allowed = Paster.canSendCommand(
                to: .current, prompt: false, secureInputEnabled: { secure },
                canControl: { _, _ in permitted })
            #expect(allowed == permitted)
        }

        /// E2
        @Test(arguments: [true, false])
        func readingASelectionStillStopsWhileSecureInputIsOn(_ secure: Bool) {
            var sent = 0
            let posted = Paster.postCommand(
                .copy, toPid: 42, secureInputEnabled: { secure }, send: { _, _ in sent += 1 })
            #expect(posted == !secure)
            #expect(sent == (secure ? 0 : 2))
        }

        /// E3
        @Test func aFailedPasteAsksForAManualOneOnlyWhileItsItemIsStillStaged() {
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            Paster.copyPlainText("staged", to: board)
            let count = board.changeCount
            #expect(Paster.needsManualPaste(delivered: false, count: count, on: board))
            #expect(!Paster.needsManualPaste(delivered: true, count: count, on: board))

            Paster.copyPlainText("newer copy", to: board)
            #expect(!Paster.needsManualPaste(delivered: false, count: count, on: board))
        }
    }
}
