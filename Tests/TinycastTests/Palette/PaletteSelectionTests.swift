import CalculatorEngine
import Foundation
import Testing

@testable import FileIndexing
@testable import Tinycast

extension PaletteSuite {
    @MainActor
    @Suite("Selection")
    struct PaletteSelectionTests {
        @Test(arguments: [
            (0, 0, 0), (0, 7, 0), (1, 3, 0), (3, Int.min, 0), (3, -1, 0),
            (3, 1, 1), (3, 2, 2), (3, 3, 2), (3, Int.max, 2)
        ])
        func selectionStaysWithinTheVisibleRows(_ count: Int, _ selection: Int, _ expected: Int) {
            let state = PaletteState()
            state.selection = selection
            #expect(state.clampedSelection(rowCount: count) == expected)
            #expect(state.selection == selection)
        }

        @Test func anEmptyLauncherHasNoSelectableRows() {
            let list = LauncherScreen.makeRows(
                hasWidgets: false, card: nil, drafts: [], favorites: [], results: [], files: [],
                fallbacks: [])
            #expect(list.rows.isEmpty)
            #expect(list.entryStart == 0)
        }

        @Test func aCalculatorCardCanBeTheOnlyRow() throws {
            let answer = try #require(
                CalcEngine.evaluate(
                    "1+2", now: Date(timeIntervalSince1970: 0), calendar: Calendar(identifier: .gregorian)))
            let list = LauncherScreen.makeRows(
                hasWidgets: false, card: .calc(answer), drafts: [], favorites: [], results: [], files: [],
                fallbacks: [])
            #expect(list.rows == [.calc(answer)])
            #expect(list.entryStart == 1)
        }

        @Test func aColorCardPrecedesAllResultKindsWithoutSelectableHeaders() {
            let color = ColorValue(red: 1, green: 0, blue: 0)
            let app = entry("Paint", kind: .application)
            let link = entry("Colors", kind: .quicklink)
            let list = LauncherScreen.makeRows(
                hasWidgets: false, card: .color(color), drafts: [], favorites: [], results: [app, link],
                files: [], fallbacks: [])
            #expect(list.rows == [.color(color), .entry(app), .entry(link)])
            #expect(list.entryStart == 1)
        }

        @Test(arguments: [(false, false, 0), (false, true, 1), (true, false, 1), (true, true, 2)])
        func favoritesFollowTheWidgetRowAndMeetingCard(
            _ widgets: Bool, _ hasMeeting: Bool, _ firstFavorite: Int
        ) {
            let now = Date(timeIntervalSince1970: 0)
            let meeting = MeetingEvent(
                id: "meeting", title: "Review", start: now, end: now.addingTimeInterval(60),
                isAllDay: false, isDeclined: false, calendarID: "work", calendarName: "Work",
                calendarColor: nil, calendarItemID: "event", link: nil)
            let file = FileSearchResult(
                url: home.appending(path: "Notes"), isDirectory: true, homeDirectory: home)
            let app = entry("Mail", kind: .application)
            let result = entry("Settings", kind: .systemSettings)
            let list = LauncherScreen.makeRows(
                hasWidgets: widgets, card: hasMeeting ? .meeting(meeting, now: now) : nil, drafts: [],
                favorites: [.file(file), .entry(app)], results: [result], files: [], fallbacks: [])

            #expect(list.entryStart == firstFavorite)
            #expect(list.rows.firstIndex(of: .widgets) == (widgets ? 0 : nil))
            #expect(list.rows.firstIndex(of: .meeting(meeting)) == (hasMeeting ? firstFavorite - 1 : nil))
            #expect(Array(list.rows.dropFirst(firstFavorite)) == [.file(file), .entry(app), .entry(result)])
        }

        @Test("E1, E5: drafts sit after the cards and before the favorites, which keep their slots")
        func draftsLeadTheFavorites() {
            let now = Date(timeIntervalSince1970: 0)
            let meeting = MeetingEvent(
                id: "meeting", title: "Review", start: now, end: now.addingTimeInterval(60),
                isAllDay: false, isDeclined: false, calendarID: "work", calendarName: "Work",
                calendarColor: nil, calendarItemID: "event", link: nil)
            let (a, b) = (draft(), draft())
            let app = entry("Mail", kind: .application)
            let list = LauncherScreen.makeRows(
                hasWidgets: true, card: .meeting(meeting, now: now), drafts: [a, b],
                favorites: [.entry(app)], results: [], files: [], fallbacks: [])
            #expect(list.rows == [.widgets, .meeting(meeting), .draft(a), .draft(b), .entry(app)])
            #expect(list.rows[list.entryStart] == .entry(app))
        }

        struct DraftMove {
            let old: [Int]
            let new: [Int]
            let from: Int
            let to: Int
        }

        private func leading(
            _ ids: [String], widgets: Bool, meeting: Bool = false
        ) -> LauncherScreen.LeadingRows {
            var layout = WidgetLayout()
            if widgets { layout.add(.notes) }
            return .init(
                query: "",
                cards: WidgetNavigation(slots: layout.slots, meetingID: meeting ? "meeting" : nil),
                draftIDs: ids)
        }

        /// A widget row, then the drafts, then two entries.
        @Test(
            "E9, E12: the highlight keeps its row as drafts come and go, or its place once it is gone",
            arguments: [
                DraftMove(old: [0, 1], new: [1], from: 1, to: 1),
                DraftMove(old: [0, 1], new: [0], from: 2, to: 2),
                DraftMove(old: [0], new: [], from: 1, to: 1),
                DraftMove(old: [0], new: [], from: 3, to: 2),
                DraftMove(old: [], new: [0], from: 1, to: 2),
                DraftMove(old: [], new: [0], from: 0, to: 0),
                DraftMove(old: [0, 1], new: [1, 0], from: 1, to: 2),
                DraftMove(old: [0, 1], new: [1], from: 4, to: 3)
            ])
        func theHighlightFollowsItsRowAsDraftsChange(_ move: DraftMove) {
            let ids = ["a", "b"]
            #expect(
                leading(move.new.map { ids[$0] }, widgets: true).selection(
                    after: leading(move.old.map { ids[$0] }, widgets: true), from: move.from,
                    count: 1 + move.new.count + 2) == move.to)
        }

        /// Three drafts and an entry; the first draft can leave in the same update as the card moves.
        @Test(
            "R9: a card coming or going above the drafts leaves the highlight on its row",
            arguments: [true, false], [true, false])
        func theHighlightFollowsItsRowPastTheCards(widgets: Bool, appears: Bool) {
            let old = leading(["a", "b", "c"], widgets: widgets, meeting: !appears)
            let first = (widgets ? 1 : 0) + (appears ? 0 : 1)
            let moved = appears ? 1 : -1
            let same = leading(["a", "b", "c"], widgets: widgets, meeting: appears)
            let fewer = leading(["b", "c"], widgets: widgets, meeting: appears)
            let cards = first + moved
            for row in 0...3 {
                #expect(same.selection(after: old, from: first + row, count: cards + 4) == cards + row)
            }
            #expect(fewer.selection(after: old, from: first + 1, count: cards + 3) == cards)
            #expect(fewer.selection(after: old, from: first + 3, count: cards + 3) == cards + 2)
        }

        @Test("E29: leaving a form returns to the row it was opened from, wherever drafts moved it")
        func leavingAFormFollowsItsRow() throws {
            let (a, b) = (draft(), draft())
            let app = LauncherScreen.Row.entry(entry("Mail", kind: .application))
            for (opened, index, back) in [
                (LauncherScreen.Row.draft(b), 1, [LauncherScreen.Row.draft(b), .draft(a), app]),
                (app, 0, [.draft(a), app])
            ] {
                let state = PaletteState()
                state.selection = index
                state.launchingEntryID = opened.id
                state.push(mode: .quicklinkEditor)
                state.launchingEntryID = nil
                try #require(state.pop(preservingSelection: true))
                #expect(state.restoredLauncherSelection(in: back) == back.firstIndex(of: opened))
            }
        }

        @Test("E30: reopening selects a query to type over, never a form's field", arguments: PaletteMode.allCases)
        func reopeningNeverSelectsAFormsField(_ mode: PaletteMode) {
            let state = PaletteState()
            state.prepare(mode: mode)
            #expect(state.selectsTextOnReopen == !mode.isNativeEditor)
        }

        private func draft() -> EditorDraft {
            EditorDraft(session: QuicklinkEditorSession(quicklink: nil))
        }

        @Test func returningToSearchFollowsTheCommandWhenItsVisitChangesTheOrder() throws {
            let calculator = LauncherScreen.Row.entry(CommandCatalog.makeEntry(.calculatorHistory))
            let clipboard = LauncherScreen.Row.entry(CommandCatalog.makeEntry(.clipboardHistory))
            let state = PaletteState()
            state.query = "hist"
            state.selection = 1
            state.launchingEntryID = clipboard.id
            state.push(mode: .clipboard)
            state.launchingEntryID = nil

            try #require(state.pop())
            #expect(state.restoredLauncherSelection(in: [clipboard, calculator]) == 0)
            #expect(state.restoredLauncherSelection(in: [.widgets, calculator, clipboard]) == 2)
            #expect(state.restoredLauncherSelection(in: [calculator]) == nil)
            state.query = "history"
            #expect(state.restoredLauncherSelection(in: [clipboard, calculator]) == nil)
        }

        @Test func returningFromAPinnedCommandAccountsForTheWidgetRow() {
            let id = RaycastExtensionCommandRef(extensionName: "hello", commandName: "greet").entryID
            let command = entry(id, kind: .raycastCommand)
            let list = LauncherScreen.makeRows(
                hasWidgets: true, card: nil, drafts: [], favorites: [.entry(command)], results: [], files: [],
                fallbacks: [])
            let state = PaletteState()
            state.prepare(mode: .launcher)
            state.noteVisible(true)
            state.selection = list.entryStart
            state.push(mode: .raycastCommand)
            state.query = "private"
            #expect(state.pop())

            #expect(state.mode == .launcher)
            #expect(state.query.isEmpty)
            #expect(state.clampedSelection(rowCount: list.rows.count) == 1)
            #expect(list.rows == [.widgets, .entry(command)])
            #expect(state.clampedSelection(rowCount: 1) == 0)
        }

        @Test func fileAndFallbackHitsStayDistinctFromTheirMatchingEntries() {
            let app = entry("Paint.app", kind: .application)
            let file = FileSearchResult(url: app.url, isDirectory: true, homeDirectory: home)
            let fallback = Fallback.builtin(.searchFiles)
            let command = entry(fallback.id, kind: .command)
            let list = LauncherScreen.makeRows(
                hasWidgets: false, card: nil, drafts: [], favorites: [], results: [app, command],
                files: [file], fallbacks: [(fallback, command)])
            #expect(list.rows == [.entry(app), .entry(command), .file(file), .fallback(fallback, command)])
            #expect(Set(list.rows.map(\.id)).count == 4)
        }

        private let home = URL(filePath: "/Users/tester", directoryHint: .isDirectory)

        private func entry(_ name: String, kind: AppEntry.Kind) -> AppEntry {
            let url = home.appending(path: name)
            return AppEntry(
                id: kind == .application ? url.path : name, name: name, url: url, bundleID: nil, kind: kind)
        }
    }
}
