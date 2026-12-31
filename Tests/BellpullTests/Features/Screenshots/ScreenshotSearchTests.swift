import Foundation
import Testing

@testable import Bellpull

extension ScreenshotSuite {
    @Suite("Search")
    @MainActor
    struct ScreenshotSearchTests {
        private let scratch: ScratchDirectory
        private let a: ScreenshotFolder

        init() throws {
            scratch = try ScratchDirectory("screenshots")
            a = try .sample(at: scratch.url.appending(path: "A", directoryHint: .isDirectory))
        }

        @Test(
            "E2–E5, E30: every word is in the name or the text",
            arguments: [
                ("invoice", ["a3.png"]), ("  INVOICE ", ["a3.png"]), ("票號 8080", ["a2.png"]),
                ("a2 8080", ["a2.png"]), ("8080", ["a3.png", "a2.png"]), ("發票 9999", []),
                ("發票\u{3000}8080", ["a2.png"]), ("%", []), ("_", []), ("８０８０ invoice", ["a3.png"]),
                ("Ínvoice", ["a3.png"]), ("號碼port", []), ("碼 port", ["a2.png"]),
                (".PNG", ["a3.png", "a2.png", "a1.png"]), ("invoice 發票", [])
            ])
        func matching(_ query: String, _ expected: [String]) async throws {
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(await scenario.search(query) == expected)
            #expect(
                scenario.library.results?.query == query.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        @Test("R7: a file name matches whatever its case, width or accents")
        func foldedNames() async throws {
            try a.add("Café 截圖１.png", text: "", minute: 5)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(await scenario.search("cafe 截圖1") == ["Café 截圖１.png"])
        }

        @Test("The last of several searches wins")
        func lastSearchWins() async throws {
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            for query in ["i", "in", "發票"] { scenario.library.search(query) }
            await scenario.library.waitUntilSettled()
            #expect(scenario.library.results?.query == "發票")
            #expect(scenario.names == ["a2.png"])
        }

        @Test("E10: unread images are counted, and one that matches appears by itself")
        func pending() async throws {
            let scenario = ScreenshotScenario(in: scratch, holdingWaits: true)
            scenario.library.apply(folders: [a.url])
            scenario.library.search("發票")
            await scenario.waitForResults { $0.pendingCount == 3 }
            try await scenario.waits.next().release()
            await scenario.waitForResults { $0.pendingCount == 2 }
            #expect(scenario.names == [])
            try await scenario.waits.next().release()
            await scenario.waitForResults { $0.pendingCount == 1 }
            #expect(scenario.names == ["a2.png"])
        }
    }
}
