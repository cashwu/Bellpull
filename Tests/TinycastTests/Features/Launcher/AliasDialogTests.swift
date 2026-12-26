import AppKit
import Carbon.HIToolbox
import Testing

@testable import Tinycast

extension LauncherSuite {
    /// The alias dialog's own keys. The panel is never ordered in, so it takes no keyboard focus.
    @MainActor
    @Suite("Alias Dialog")
    struct AliasDialogTests {
        private struct Outcome: Equatable {
            var prefilled: String?
            var answer: String?
        }

        /// Replaces the prefilled text with `typed`, then presses one key.
        private func edit(current: String, typed: String, key: Int) async throws -> Outcome {
            let preferences = try ScratchDefaults("alias-dialog")
            let press = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                    context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                    keyCode: UInt16(key)))
            var outcome = Outcome()
            let dialogs = DialogController(
                settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
                onPresentationChanged: { _ in },
                orderPanel: { panel in
                    panel.focusFirstTextField()
                    if let editor = panel.firstResponder as? NSTextView {
                        outcome.prefilled = editor.string
                        editor.insertText(
                            typed, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
                    }
                    panel.sendEvent(press)
                })
            outcome.answer = await dialogs.editAlias(name: "Calculator History", current: current)
            return outcome
        }

        @Test("E1, E2: Return answers with the text typed over the current alias")
        func returnAnswersWithTheText() async throws {
            #expect(
                try await edit(current: "", typed: "zq", key: kVK_Return)
                    == Outcome(prefilled: "", answer: "zq"))
            #expect(
                try await edit(current: "zq", typed: "other", key: kVK_Return)
                    == Outcome(prefilled: "zq", answer: "other"))
        }

        @Test("E3: clearing the field answers with nothing, which is not a cancel")
        func clearingAnswersWithEmptyText() async throws {
            #expect(
                try await edit(current: "zq", typed: "", key: kVK_Return)
                    == Outcome(prefilled: "zq", answer: ""))
        }

        @Test("E4: Escape answers nil whatever was typed")
        func escapeCancels() async throws {
            #expect(
                try await edit(current: "zq", typed: "other", key: kVK_Escape)
                    == Outcome(prefilled: "zq", answer: nil))
        }
    }
}
