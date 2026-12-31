import CalculatorEngine
import Foundation
import Testing

@testable import FileIndexing
@testable import Bellpull

extension LauncherSuite {
    /// Where the highlight lands after an alias edit. The example numbers are the design's.
    @MainActor
    @Suite("Alias Selection")
    struct AliasSelectionTests {
        private typealias Row = LauncherScreen.Row

        private let history = CommandCatalog.makeEntry(.calculatorHistory)
        private let links = CommandCatalog.makeEntry(.searchQuicklinks)
        private let files = CommandCatalog.makeEntry(.searchFiles)

        private func rows(
            card: LauncherList.LeadCard? = nil, _ results: [AppEntry], files: [FileSearchResult] = []
        ) -> [Row] {
            LauncherScreen.makeRows(
                hasWidgets: false, card: card, drafts: [], favorites: [], results: results, files: files,
                fallbacks: [(.builtin(.searchFiles), self.files)]
            ).rows
        }

        @Test("E9: the highlight follows the row to the top")
        func theHighlightFollowsTheRow() {
            let after = rows([links, history])
            #expect(LauncherScreen.selection(following: links.id, from: 1, in: after) == 0)
        }

        @Test("E10: a row that left keeps the position, clamped to the whole list")
        func aRowThatLeftKeepsThePosition() {
            let home = URL(filePath: "/Users/tester", directoryHint: .isDirectory)
            let file = FileSearchResult(
                url: home.appending(path: "Notes"), isDirectory: true, homeDirectory: home)
            let after = rows([links], files: [file])
            #expect(after.count == 3)
            #expect(LauncherScreen.selection(following: history.id, from: 1, in: after) == 1)
            #expect(LauncherScreen.selection(following: history.id, from: 9, in: after) == 2)
            #expect(LauncherScreen.selection(following: history.id, from: 0, in: rows([])) == 0)
            #expect(LauncherScreen.selection(following: history.id, from: 3, in: []) == 0)
        }

        @Test("E11: a typed address above the row is counted")
        func theAddressRowIsCounted() throws {
            let address = try #require(CommandCatalog.openInBrowser(for: "example.com"))
            let after = rows([address, history, links])
            #expect(LauncherScreen.selection(following: history.id, from: 2, in: after) == 1)
        }

        @Test("E14: a card that appeared and a changed entry still find the row")
        func aNewCardAndAChangedEntryStillFindTheRow() {
            let now = Date(timeIntervalSince1970: 0)
            let meeting = MeetingEvent(
                id: "meeting", title: "Review", start: now, end: now.addingTimeInterval(60),
                isAllDay: false, isDeclined: false, calendarID: "work", calendarName: "Work",
                calendarColor: nil, calendarItemID: "event", link: nil)
            var updated = history
            updated.subtitle = "Updated"
            let after = rows(card: .meeting(meeting, now: now), [updated, links])
            #expect(LauncherScreen.selection(following: history.id, from: 0, in: after) == 1)
        }

        @Test("E14: a command listed alone above the fallbacks is found")
        func aCommandListedAloneIsFound() {
            let command = AppEntry(CustomCommand(name: "Deploy", command: "true"))
            let after = rows([command])
            #expect(after.count == 2)
            #expect(LauncherScreen.selection(following: command.id, from: 1, in: after) == 0)
        }

        @Test("E12: only the launcher still showing the same query moves its highlight")
        func onlyTheSameLauncherScreenMovesItsHighlight() {
            let state = PaletteState()
            state.prepare(mode: .launcher)
            state.query = "zq"
            state.noteVisible(true)
            let generation = state.queryGeneration
            #expect(LauncherScreen.stillShows(generation: generation, in: state))

            state.noteVisible(false)
            #expect(!LauncherScreen.stillShows(generation: generation, in: state))
            state.noteVisible(true)
            state.mode = .clipboard
            #expect(!LauncherScreen.stillShows(generation: generation, in: state))
            state.mode = .launcher
            #expect(LauncherScreen.stillShows(generation: generation, in: state))
            state.query = "zqx"
            #expect(!LauncherScreen.stillShows(generation: generation, in: state))
            state.query = "zq"
            #expect(!LauncherScreen.stillShows(generation: generation, in: state))
        }
    }
}
