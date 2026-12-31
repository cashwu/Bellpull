import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing

@testable import Bellpull

extension PaletteSuite {
    @MainActor
    @Suite("Space")
    struct PaletteSpaceTests {
        private let panel = PalettePanel(rootView: Color.clear)
        private let state = PaletteState()
        private let field = Field()

        init() throws {
            panel.becomesKeyOnlyIfNeeded = true
            panel.paletteState = state
            field.isFieldEditor = true
            panel.contentView = field
            try #require(panel.makeFirstResponder(field))
        }

        /// What reached the handler, as the repeat flags it was told, and whether the field got the key.
        private func press(
            _ code: Int = kVK_Space, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false,
            handled: Bool = true
        ) throws -> (asked: [Bool], typed: Bool) {
            var asked: [Bool] = []
            panel.onSpace = {
                asked.append($0)
                return handled
            }
            defer { panel.onSpace = nil }
            field.receivedKey = false
            panel.sendEvent(try key(code, modifiers, isRepeat: isRepeat))
            return (asked, field.receivedKey)
        }

        @Test("R26: a handled Space never reaches the field, and any other does")
        func handled() throws {
            #expect(try press() == ([false], false))
            #expect(try press(isRepeat: true) == ([true], false))
            #expect(try press(handled: false) == ([false], true))
            #expect(try press(kVK_ANSI_A) == ([], true))
        }

        @Test(
            "R26: a modified Space keeps its own meaning",
            arguments: [NSEvent.ModifierFlags.shift, .option, .control])
        func modified(_ modifiers: NSEvent.ModifierFlags) throws {
            #expect(try press(kVK_Space, modifiers).asked == [])
        }

        @Test("R26: an input method composing text keeps Space")
        func composing() throws {
            field.setMarkedText(
                "ㄈㄚ", selectedRange: NSRange(location: 2, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0))
            #expect(try press() == ([], true))
            field.unmarkText()
        }

        @Test("R26: an open menu keeps Space from the list behind it")
        func menuOpen() throws {
            state.menuOpen = true
            #expect(try press().asked == [])
        }

        @Test("R27: the preview hands over bare arrows, and leaves them alone when not taken")
        func previewArrows() throws {
            let preview = PaletteQuickLookController()
            var moves: [String] = []
            var isTaken = true
            preview.onArrow = {
                moves.append("\($1) \($0)")
                return isTaken
            }
            for code in [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow] {
                #expect(preview.previewPanel(nil, handle: try key(code, [.function, .numericPad])))
            }
            #expect(moves == ["horizontal -1", "horizontal 1", "vertical -1", "vertical 1"])
            #expect(!preview.previewPanel(nil, handle: try key(kVK_LeftArrow, .command)))
            #expect(!preview.previewPanel(nil, handle: try key(kVK_ANSI_A)))
            #expect(moves.count == 4)
            isTaken = false
            #expect(!preview.previewPanel(nil, handle: try key(kVK_LeftArrow)))
        }

        @Test("R27: a bare Escape or Space closes the preview, and any other key is left to it")
        func previewClosingKeys() throws {
            #expect(PaletteQuickLookController.isClosingKey(try key(kVK_Escape)))
            #expect(PaletteQuickLookController.isClosingKey(try key(kVK_Space)))
            #expect(!PaletteQuickLookController.isClosingKey(try key(kVK_Space, [], isRepeat: true)))
            #expect(!PaletteQuickLookController.isClosingKey(try key(kVK_Escape, .shift)))
            #expect(!PaletteQuickLookController.isClosingKey(try key(kVK_Space, .option)))
            #expect(!PaletteQuickLookController.isClosingKey(try key(kVK_ANSI_A)))
        }

        private func key(
            _ code: Int, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false
        ) throws -> NSEvent {
            try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                    context: nil, characters: " ", charactersIgnoringModifiers: " ",
                    isARepeat: isRepeat, keyCode: UInt16(code)))
        }
    }
}

private final class Field: NSTextView {
    var receivedKey = false

    override func keyDown(with event: NSEvent) { receivedKey = true }
}
