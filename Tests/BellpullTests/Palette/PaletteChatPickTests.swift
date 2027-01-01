import Foundation
import Testing

@testable import Bellpull

extension PaletteSuite {
    /// Choosing something for a chat. The example numbers are those of the chat content design.
    @MainActor
    @Suite("Chat Pick")
    struct PaletteChatPickTests {
        private static func quickAI() -> PaletteState {
            let state = PaletteState()
            state.noteVisible(true)
            state.prepare(mode: .ai)
            state.query = "abc"
            return state
        }

        private static func picking() -> (state: PaletteState, pick: UUID) {
            let state = quickAI()
            state.push(mode: .clipboard)
            return (state, state.beginChatPick())
        }

        @Test("E9: a pick made in Quick AI ends there, with the typed line and the caret after it")
        func endingReturnsToQuickAI() {
            let (state, pick) = Self.picking()
            #expect(state.chatPick == pick)
            let rewrites = state.queryRewriteToken
            #expect(state.endChatPick())
            #expect(state.mode == .ai)
            #expect(state.query == "abc")
            #expect(state.queryRewriteToken != rewrites)
            #expect(state.chatPick == nil)
            #expect(!state.endChatPick())
            #expect(state.mode == .ai)
        }

        @Test("E9: going back does the same")
        func goingBackReturnsToQuickAI() {
            let (state, _) = Self.picking()
            let rewrites = state.queryRewriteToken
            #expect(state.pop())
            #expect(state.mode == .ai)
            #expect(state.query == "abc")
            #expect(state.queryRewriteToken != rewrites)
        }

        @Test("E10: one made from the AI Chat window leaves nothing behind it")
        func endingWithNothingBehind() {
            let state = PaletteState()
            state.noteVisible(true)
            state.prepare(mode: .screenshots)
            _ = state.beginChatPick()
            #expect(state.endChatPick())
            #expect(state.mode == .launcher)
            #expect(!state.canGoBack)
        }

        @Test("E11: closing the palette ends the pick, so Clipboard History opened next is its own")
        func closingEndsThePick() {
            let (state, _) = Self.picking()
            state.noteVisible(false)
            #expect(state.chatPick == nil)
            #expect(state.mode == .ai)
            #expect(state.query == "abc")
            state.noteVisible(true)
            state.push(mode: .clipboard)
            #expect(state.chatPick == nil)
        }

        @Test("R4: any other screen ends the pick, and goes back to Quick AI rather than to the picker")
        func anotherScreenEndsThePick() {
            let (pushed, _) = Self.picking()
            pushed.push(mode: .screenshots)
            #expect(pushed.chatPick == nil)
            #expect(pushed.pop())
            #expect(pushed.mode == .ai)
            #expect(pushed.query == "abc")

            for leave: (PaletteState) -> Void in [
                { $0.prepare(mode: .launcher) }, { _ = $0.pop() }, { $0.removeScreen(.clipboard) },
                { $0.mode = .launcher }
            ] {
                let (state, _) = Self.picking()
                leave(state)
                #expect(state.chatPick == nil)
            }
        }
    }
}
