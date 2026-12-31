import Foundation
import Testing

@testable import Bellpull

extension PaletteSuite {
    @MainActor
    @Suite("Navigation")
    struct PaletteNavigationTests {
        nonisolated static let editors: [PaletteMode] = [
            .snippetEditor, .quicklinkEditor, .eventEditor, .customCommandEditor
        ]

        static func searchingLauncher() -> PaletteState {
            let state = PaletteState()
            state.prepare(mode: .launcher)
            state.query = "clipboard"
            state.selection = 3
            return state
        }

        // MARK: Screen motions

        @Test func aScreensQueryIsClearedWithoutTouchingTheOthers() {
            let state = Self.searchingLauncher()
            state.push(mode: .ai)
            state.query = "half changed"
            state.push(mode: .aiHistory)
            state.query = "docs"
            state.clearQuery(of: .ai)
            #expect(state.query == "docs")
            #expect(state.backStack.map(\.query) == ["clipboard", ""])
        }

        @Test func aPreparedScreenIsARootWithNothingBehindIt() {
            #expect(!Self.searchingLauncher().canGoBack)
        }

        @Test func aPushedScreenOpensAsFreshAsAPreparedOne() {
            let state = Self.searchingLauncher()
            state.push(mode: .clipboard)
            #expect(state.mode == .clipboard)
            #expect(state.query.isEmpty)
            #expect(state.selection == 0)
            #expect(state.canGoBack, "the screen it was pushed over is still there to return to")
        }

        @Test func theBackStepRestoresTheScreenItsQueryAndItsSelection() {
            let state = Self.searchingLauncher()
            state.push(mode: .clipboard)
            state.emojiCategoryFilter = .pinned
            state.emojiGridColumnsOverride = .six

            #expect(state.pop())
            #expect(state.mode == .launcher)
            #expect(state.query == "clipboard")
            #expect(state.selection == 3)
            #expect(!state.canGoBack, "the restored screen is the root again")
            #expect(state.restoredSelection == 3)

            #expect(!state.pop(), "a root has nowhere left to go")
            #expect(state.mode == .launcher, "a refused back step leaves the screen untouched")
            #expect(state.query == "clipboard")
            state.query = "files"
            #expect(state.restoredSelection == nil)
        }

        @Test func disablingEmojiClosesThePickerAndSkipsItOnTheWayBack() {
            let state = Self.searchingLauncher()
            state.push(mode: .emoji)
            state.push(mode: .clipboard)
            state.query = "copy"
            state.removeScreen(.emoji)
            #expect(state.mode == .clipboard)
            #expect(state.query == "copy")
            #expect(state.pop())
            #expect(state.mode == .launcher)
            #expect(state.query == "clipboard")
            state.push(mode: .emoji)
            state.removeScreen(.emoji)
            #expect(state.mode == .launcher)
            #expect(!state.canGoBack)
        }

        @Test func aFreshEmojiScreenRestoresAllCategoriesAndTheConfiguredGrid() {
            let state = Self.searchingLauncher()
            state.emojiCategoryFilter = .category(.flags)
            state.emojiGridColumnsOverride = .ten
            state.prepare(mode: .emoji)
            #expect(state.emojiCategoryFilter == .all)
            #expect(state.emojiGridColumnsOverride == nil)
        }

        /// A list snapped to the top would throw away the very selection being restored.
        @Test func aBackStepScrollsTheRestoredRowIntoViewInsteadOfToTheTop() {
            let state = Self.searchingLauncher()
            state.push(mode: .emoji)
            let reset = state.resetToken
            let follow = state.followToken
            #expect(state.pop())
            #expect(state.resetToken == reset)
            #expect(state.followToken != follow)
        }

        @Test func historyReturnsToTheChatDraftAndChatToTheSearchThatFoundIt() {
            let state = Self.searchingLauncher()
            state.push(mode: .ai)
            state.query = "why is the sky blue"
            state.push(mode: .aiHistory)
            #expect(state.pop())
            #expect(state.mode == .ai)
            #expect(state.query == "why is the sky blue")
            #expect(state.pop())
            #expect(state.mode == .launcher)
            #expect(state.query == "clipboard")
        }

        /// `replace` is for a screen swapping its own contents, which is not a step of its own.
        @Test func startingANewChatIsNotAStepOfItsOwn() {
            let state = Self.searchingLauncher()
            state.push(mode: .ai)
            state.replace(mode: .ai)
            #expect(state.canGoBack, "whatever chat was opened over is kept")
            #expect(state.pop())
            #expect(state.mode == .launcher, "one back step still lands on the launcher")
        }

        @Test func aSummonIsANewRootNotAStepOntoTheOldStack() {
            let state = Self.searchingLauncher()
            state.push(mode: .clipboard)
            state.prepare(mode: .emoji)
            #expect(!state.canGoBack)
        }

        @Test func closingTheTabRingDropsTheStackWithoutDisturbingTheScreen() {
            let state = Self.searchingLauncher()
            state.push(mode: .clipboard)
            state.resetNavigation()
            #expect(!state.canGoBack)
            #expect(state.mode == .clipboard)
        }

        @Test func aRingHopCarriesTheQueryAndRowAndStepsBackAcross() {
            let state = Self.searchingLauncher()
            state.pushCarryingQuery(mode: .clipboard)
            #expect(state.mode == .clipboard)
            #expect(state.query == "clipboard")
            #expect(state.selection == 3)
            #expect(state.pop())
            #expect(state.mode == .launcher)
            #expect(state.query == "clipboard")
        }

        @Test func tabbingOutOfChatLeavesTheDraftToComeBackTo() {
            let state = Self.searchingLauncher()
            state.push(mode: .ai)
            state.query = "why is the sky blue"
            state.push(mode: .clipboard)
            #expect(state.pop())
            #expect(state.mode == .ai)
            #expect(state.query == "why is the sky blue")
            #expect(state.pop())
            #expect(state.mode == .launcher, "a second step reaches the launcher the ring started on")
        }

        // MARK: Editors

        @Test func leavingASnippetEditorRestoresItsBrowserAndReleasesTheKeyboard() {
            let state = Self.searchingLauncher()
            state.push(mode: .snippets)
            state.query = "sign-off"
            state.selection = 2
            state.push(mode: .snippetEditor)
            #expect(state.query.isEmpty, "the editor does not inherit the browser query")
            state.noteEditingField(true)

            #expect(state.pop(preservingSelection: true))
            #expect(state.mode == .snippets)
            #expect(state.query == "sign-off")
            #expect(state.selection == 2)
            #expect(state.restoredSelection == 2)
            #expect(!state.isEditingField)

            state.query = "new search"
            #expect(state.restoredSelection == nil, "typing a new query releases the restored row")
            #expect(state.pop())
            #expect(state.mode == .launcher, "the browser still returns to the launcher search")
            #expect(state.query == "clipboard")
        }

        @Test func aFreshSummonReleasesTheRestoredSelection() {
            let state = Self.searchingLauncher()
            state.push(mode: .snippets)
            state.selection = 2
            state.push(mode: .snippetEditor)
            #expect(state.pop(preservingSelection: true))
            #expect(state.restoredSelection == 2)
            state.prepare(mode: .snippets)
            #expect(state.restoredSelection == nil)
        }

        @Test func leavingAQuicklinkEditorRestoresItsBrowserQueryAndRow() {
            let state = Self.searchingLauncher()
            state.push(mode: .quicklinks)
            state.query = "GitHub"
            state.selection = 1
            state.push(mode: .quicklinkEditor)
            #expect(state.mode.isNativeEditor)
            #expect(state.query.isEmpty, "the editor does not inherit the browser query")

            #expect(state.pop(preservingSelection: true))
            #expect(state.mode == .quicklinks)
            #expect(state.query == "GitHub")
            #expect(state.restoredSelection == 1)

            state.pushCarryingQuery(mode: .launcher)
            #expect(state.restoredSelection == nil, "a ring hop does not carry the restored row along")
        }

        @Test(arguments: [PaletteMode.raycastCommand, .quicklinks])
        func nativeEditorKeyboardRoutingExcludesExtensionsAndBrowsers(_ mode: PaletteMode) {
            #expect(!mode.isNativeEditor)
        }

        @Test(arguments: PaletteMode.allCases)
        func aFormIsShownByANativeEditor(_ mode: PaletteMode) {
            let state = PaletteState()
            state.mode = mode
            #expect(state.showsForm == mode.isNativeEditor)
        }

        @Test func leavingAnEventEditorRestoresTheLauncherQueryAndRow() {
            let state = Self.searchingLauncher()
            state.query = "Create Event"
            state.push(mode: .eventEditor)
            state.noteEditingField(true)
            #expect(state.mode.isNativeEditor)
            #expect(state.query.isEmpty, "the editor does not inherit the launcher query")

            #expect(state.pop(preservingSelection: true))
            #expect(state.mode == .launcher)
            #expect(state.query == "Create Event")
            #expect(state.restoredSelection == 3)
            #expect(!state.isEditingField)
        }

        @Test func leavingACommandEditorRestoresTheLauncherQueryAndRow() {
            let state = Self.searchingLauncher()
            state.query = "Create Custom Command"
            state.push(mode: .customCommandEditor)
            state.noteEditingField(true)
            #expect(state.mode.isNativeEditor)
            #expect(state.query.isEmpty, "the editor does not inherit the launcher query")

            #expect(state.pop(preservingSelection: true))
            #expect(state.mode == .launcher)
            #expect(state.query == "Create Custom Command")
            #expect(state.restoredSelection == 3)
            #expect(!state.isEditingField)
        }

        @Test func closingACommandEditorRestoresItsBrowserThenTheRootSearch() {
            let state = Self.searchingLauncher()
            state.push(mode: .customCommands)
            state.query = "Screens"
            state.selection = 2
            state.push(mode: .customCommandEditor)
            state.noteEditingField(true)

            #expect(state.pop(preservingSelection: true))
            #expect(state.mode == .customCommands)
            #expect(state.query == "Screens")
            #expect(state.restoredSelection == 2)
            #expect(!state.isEditingField)
            #expect(state.pop())
            #expect(state.mode == .launcher)
        }

        @Test(arguments: [PaletteMode.eventEditor, .customCommandEditor])
        func anEditorSummonedDirectlyStartsWithoutAPreviousScreen(_ mode: PaletteMode) {
            let state = Self.searchingLauncher()
            state.prepare(mode: mode)
            #expect(!state.canGoBack)
        }

        @Test(arguments: editors)
        func switchingAwayFromAnEditorNeverRestoresItWithoutItsSession(_ editor: PaletteMode) {
            let state = Self.searchingLauncher()
            state.push(mode: editor)
            state.push(mode: .fileSearch)
            #expect(state.pop())
            #expect(state.mode == .launcher)
            #expect(state.query == "clipboard")
            #expect(!state.canGoBack)
        }

        @Test(arguments: editors)
        func switchingBetweenEditorsPreservesOnlyTheOriginalBrowser(_ editor: PaletteMode) {
            let state = Self.searchingLauncher()
            state.push(mode: editor)
            state.push(mode: .quicklinkEditor)
            #expect(state.pop())
            #expect(state.mode == .launcher)
            #expect(!state.canGoBack)
        }

        @Test(arguments: editors)
        func aDirectlySummonedEditorLeavesNoDeadBackFrame(_ editor: PaletteMode) {
            let state = Self.searchingLauncher()
            state.prepare(mode: editor)
            state.push(mode: .fileSearch)
            #expect(!state.canGoBack)
        }

        // MARK: Clipboard History over a form

        static let selected = NSRange(location: 3, length: 2)

        static func clipboardOver(_ editor: PaletteMode) -> PaletteState {
            let state = searchingLauncher()
            state.noteVisible(true)
            state.push(mode: editor)
            state.push(mode: .clipboard, fieldSelection: selected)
            return state
        }

        @Test("E18, E19: Clipboard History goes back to the form and its selection", arguments: editors)
        func clipboardHistoryKeepsTheFormUnderneath(_ editor: PaletteMode) {
            let state = Self.clipboardOver(editor)
            #expect(state.returnsToForm)
            #expect(state.pop())
            #expect(state.mode == editor)
            #expect(!state.returnsToForm)
            #expect(state.formReturn == FormReturn(selection: Self.selected, pasting: nil))
            state.finishFormReturn()
            #expect(state.formReturn == nil)
            #expect(state.pop())
            #expect(state.mode == .launcher)
            #expect(state.query == "clipboard")
        }

        @Test("R13: a form summoned directly is still the way back", arguments: editors)
        func aDirectlySummonedFormIsReturnedTo(_ editor: PaletteMode) {
            let state = PaletteState()
            state.prepare(mode: editor)
            state.push(mode: .clipboard)
            #expect(state.returnsToForm)
            #expect(!state.formTakesPaste)
            #expect(state.pop())
            #expect(state.mode == editor)
            #expect(state.formReturn == nil, "no field had the keyboard, so none is owed a selection")
            #expect(!state.canGoBack)
        }

        @Test("E17: a paste hands the form the pasteboard it was made for")
        func popToFormCarriesThePaste() {
            let state = Self.clipboardOver(.quicklinkEditor)
            #expect(state.formTakesPaste)
            #expect(state.popToForm(pasting: 7))
            #expect(state.mode == .quicklinkEditor)
            #expect(state.formReturn == FormReturn(selection: Self.selected, pasting: 7))
        }

        @Test("E26: another screen opened over Clipboard History leaves the form behind", arguments: editors)
        func aScreenOverClipboardHistoryDropsTheForm(_ editor: PaletteMode) {
            for carriesQuery in [false, true] {
                let state = Self.clipboardOver(editor)
                state.query = "copied"
                if carriesQuery {
                    state.pushCarryingQuery(mode: .fileSearch)
                } else {
                    state.push(mode: .fileSearch)
                }
                #expect(state.pop())
                #expect(state.mode == .clipboard)
                #expect(state.query == "copied")
                #expect(!state.returnsToForm)
                #expect(state.pop())
                #expect(state.mode == .launcher)
                #expect(state.query == "clipboard")
            }
        }

        @Test("E33: closing the palette over a form ends the way back to it")
        func hidingForgetsTheFormUnderneath() {
            let state = Self.clipboardOver(.snippetEditor)
            state.noteVisible(false)
            state.noteVisible(true)
            #expect(state.mode == .clipboard)
            #expect(!state.returnsToForm)
            #expect(!state.popToForm(pasting: 7))
            #expect(state.mode == .clipboard)
            #expect(state.pop())
            #expect(state.mode == .launcher)
        }

        @Test("E27, E32: a form turned off or saved underneath is skipped", arguments: editors)
        func aRemovedFormIsNotReturnedTo(_ editor: PaletteMode) {
            let state = Self.clipboardOver(editor)
            state.query = "copied"
            state.removeScreen(editor)
            #expect(state.mode == .clipboard)
            #expect(state.query == "copied")
            #expect(!state.returnsToForm)
            #expect(state.pop())
            #expect(state.mode == .launcher)
        }

        @Test("E34: whatever leaves the form again cancels what its field was owed")
        func leavingTheFormDropsThePendingPaste() {
            let leaves: [(PaletteState) -> Void] = [
                { $0.push(mode: .fileSearch) }, { $0.prepare(mode: .launcher) }, { _ = $0.pop() },
                { $0.noteVisible(false) }
            ]
            for leave in leaves {
                let state = Self.clipboardOver(.quicklinkEditor)
                state.popToForm(pasting: 7)
                leave(state)
                #expect(state.formReturn == nil)
            }
        }

        @Test func clearingAScreensQueryKeepsTheFormsSelection() {
            let state = Self.clipboardOver(.quicklinkEditor)
            state.clearQuery(of: .quicklinkEditor)
            #expect(state.pop())
            #expect(state.formReturn?.selection == Self.selected)
        }

        // MARK: Preserved selection

        static func preservedClipboard() -> PaletteState {
            let state = PaletteState()
            state.prepare(mode: .clipboard)
            state.query = "draft"
            state.clipboardFilter = .text
            state.query = ""
            state.clipboardFilter = .all
            state.selection = 2
            state.preserveSelection()
            return state
        }

        @Test func aProgrammaticChangeKeepsItsChosenRowThroughTheObservers() {
            let state = Self.preservedClipboard()
            state.clipboardFilter = .all
            #expect(state.selection == 2)
            #expect(state.restoredSelection == 2)
        }

        @Test func aNewTypeFilterReleasesThePreservedSelection() {
            let state = Self.preservedClipboard()
            state.clipboardFilter = .link
            #expect(state.restoredSelection == nil)
        }

        @Test func aNewQueryReleasesThePreservedSelection() {
            let state = Self.preservedClipboard()
            state.clipboardFilter = .link
            state.selection = 1
            state.preserveSelection()
            #expect(state.restoredSelection == 1)
            state.query = "another"
            #expect(state.restoredSelection == nil)
        }

        // MARK: Pasted queries

        @Test func aMultiLinePasteCollapsesToOneLineWithNoEdgeBreaks() {
            let state = Self.searchingLauncher()
            state.query = "\nfirst pasted row,\r\nsecond pasted row\u{2028}third\n"
            #expect(state.collapseQueryLineBreaks())
            #expect(state.query == "first pasted row, second pasted row third")
        }

        @Test func aSingleLineQueryIsLeftAlone() {
            let state = Self.searchingLauncher()
            state.query = "first pasted row, second pasted row third"
            #expect(!state.collapseQueryLineBreaks())
            #expect(state.query == "first pasted row, second pasted row third")
        }

        // MARK: Hover arming

        static let rest = CGPoint(x: 400, y: 300)

        static func shown() -> PaletteState {
            let state = PaletteState()
            state.disarmHoverHighlight(pointerAt: rest)
            return state
        }

        static func armed() -> PaletteState {
            let state = shown()
            state.notePointerMoved(to: CGPoint(x: rest.x + 40, y: rest.y))
            return state
        }

        @Test func aPaletteJustShownIsDisarmed() {
            let state = Self.shown()
            #expect(!state.hoverHighlightArmed)
            state.notePointerMoved(to: Self.rest)
            #expect(!state.hoverHighlightArmed, "a mouse-moved event that has not moved arms nothing")
        }

        @Test func switchingModeDisarmsTheHighlightAgain() {
            let state = Self.armed()
            state.prepare(mode: .clipboard)
            #expect(!state.hoverHighlightArmed)
        }

        @Test func aPointerMovedAcrossThePanelArmsTheHighlight() {
            #expect(Self.armed().hoverHighlightArmed)
        }

        @Test func movementIsMeasuredAsADistanceNotPerAxis() {
            let state = Self.shown()
            state.notePointerMoved(to: CGPoint(x: Self.rest.x + 3, y: Self.rest.y + 3))
            #expect(state.hoverHighlightArmed)
        }

        @Test func movementAccumulatesWhileTheAnchorHolds() {
            let state = Self.shown()
            for step in 1...4 {
                state.notePointerMoved(to: CGPoint(x: Self.rest.x + CGFloat(step), y: Self.rest.y))
            }
            #expect(state.hoverHighlightArmed)
        }

        @Test func aScrollDropsTheHighlight() {
            let state = Self.armed()
            state.disarmHoverHighlight(pointerAt: Self.rest)
            #expect(!state.hoverHighlightArmed)
        }

        /// Each scroll event re-anchors, so pointer drift cannot accumulate into a deliberate move.
        @Test func aWheelNudgingThePointerStaysDisarmedForTheWholeGesture() {
            let state = Self.armed()
            for step in 1...20 {
                let nudged = CGPoint(x: Self.rest.x + CGFloat(step), y: Self.rest.y)
                state.disarmHoverHighlight(pointerAt: nudged)
                state.notePointerMoved(to: nudged)
            }
            #expect(!state.hoverHighlightArmed)
        }

        @Test func onlyARealMoveRearmsAfterAScroll() {
            let state = Self.armed()
            state.disarmHoverHighlight(pointerAt: Self.rest)
            // The mouse-moved AppKit delivers as the gesture ends carries the pointer it already had.
            state.notePointerMoved(to: Self.rest)
            #expect(!state.hoverHighlightArmed, "the gesture's own trailing mouse-moved")
            state.notePointerMoved(to: CGPoint(x: Self.rest.x + 2, y: Self.rest.y + 1))
            #expect(!state.hoverHighlightArmed, "a hand resting on the mouse jogging it a point")
            state.notePointerMoved(to: CGPoint(x: Self.rest.x + 12, y: Self.rest.y))
            #expect(state.hoverHighlightArmed)
        }

        @Test func disarmingBumpsTheTokenThatClearsLitRows() {
            let state = Self.armed()
            let token = state.hoverDisarmToken
            state.disarmHoverHighlight(pointerAt: Self.rest)
            #expect(state.hoverDisarmToken != token)
        }

        /// A scroll over a disarmed palette, so neither it nor arming may re-render rows.
        static func disarmedAgain() -> PaletteState {
            let state = armed()
            state.disarmHoverHighlight(pointerAt: rest)
            return state
        }

        @Test func anAlreadyDisarmedPaletteBumpsNothing() {
            let state = Self.disarmedAgain()
            let quiet = state.hoverDisarmToken
            state.disarmHoverHighlight(pointerAt: Self.rest)
            state.notePointerMoved(to: Self.rest)
            #expect(state.hoverDisarmToken == quiet)
        }

        @Test func armingIsSilentSoPointerMovementNeverRebuilds() {
            let state = Self.disarmedAgain()
            let quiet = state.hoverDisarmToken
            state.disarmHoverHighlight(pointerAt: Self.rest)
            state.notePointerMoved(to: Self.rest)
            state.notePointerMoved(to: CGPoint(x: Self.rest.x + 40, y: Self.rest.y))
            #expect(state.hoverDisarmToken == quiet)
        }
    }
}
