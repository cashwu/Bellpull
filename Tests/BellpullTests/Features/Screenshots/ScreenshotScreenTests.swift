import AppKit
import SwiftUI
import Synchronization
import Testing

@testable import Bellpull

/// Renders nothing until released, and notes which pictures are still held afterwards.
@MainActor
private final class HeldRenderer {
    private struct Picture { weak var image: NSImage? }

    var isReleased = false
    private(set) var asked: Set<String> = []
    private var pictures: [String: Picture] = [:]

    var finished: Set<String> { Set(pictures.keys) }

    func isAlive(_ name: String) -> Bool { pictures[name]?.image != nil }

    /// Ignores cancellation, as Quick Look does.
    func render(_ url: URL, maxPixel: CGFloat) async -> NSImage? {
        asked.insert(url.lastPathComponent)
        while !isReleased { await Task.yield() }
        let image = await FilePreviewThumbnail.loadAsync(url, maxPixel: maxPixel)
        pictures[url.lastPathComponent] = Picture(image: image)
        return image
    }
}

/// Set once the cloud has delivered the file.
private final class Downloaded: Sendable {
    let isTrue = Mutex(false)
}

extension ScreenshotSuite {
    @Suite("Screen", .timeLimit(.minutes(1)))
    @MainActor
    struct ScreenshotScreenTests {
        private let scratch: ScratchDirectory
        private let preferences: ScratchDefaults
        private let settings: AppSettings
        private let a: ScreenshotFolder

        init() throws {
            scratch = try ScratchDirectory("screenshots-screen")
            preferences = try ScratchDefaults("screenshots-screen")
            settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            a = try .sample(at: scratch.url.appending(path: "A", directoryHint: .isDirectory))
        }

        private func app(
            _ scenario: ScreenshotScenario? = nil,
            write: @escaping ScreenshotCoordinator.Write = { await ScreenshotPasteboard.write($0, to: $1) }
        ) -> ScreenshotApp {
            ScreenshotApp(
                scenario ?? ScreenshotScenario(in: scratch), settings: settings, in: scratch,
                preferences: preferences, write: write)
        }

        /// A file that arrives from the cloud, which the folder watcher is not told of.
        private func downloading(
            _ name: String, once isDownloaded: Downloaded
        ) throws -> ScreenshotScenario {
            try a.add(name, text: "", minute: 4)
            return ScreenshotScenario(
                in: scratch,
                isCloudOnly: { path, _ in
                    path.hasSuffix(name) && !isDownloaded.isTrue.withLock { $0 }
                })
        }

        private func results(
            _ names: [String], query: String = "", pending: Int = 0, unreadable: [URL] = []
        ) -> ScreenshotResults {
            ScreenshotResults(
                query: query,
                images: names.map {
                    ScreenshotImage(
                        url: URL(filePath: "/A/\($0)"), createdAt: .distantPast, modifiedAt: .distantPast)
                },
                pendingCount: pending, unreadableFolders: unreadable)
        }

        // MARK: - Command

        @Test("E18: the command comes and goes with the feature, and its screen closes")
        func commandFollowsSwitch() async {
            let app = app()
            app.coordinator.applySettings()
            #expect(!app.listsCommand)
            app.coordinator.show()
            #expect(app.events == [])

            await app.open([a.url])
            #expect(app.listsCommand)
            #expect(app.palette.mode == .screenshots)

            settings.screenshotsEnabled = false
            app.coordinator.applySettings()
            #expect(!app.listsCommand)
            #expect(app.palette.mode == .launcher)
        }

        @Test("R21: a screen opened over it does not lead back once it is off")
        func leavesBackStack() async {
            let app = app()
            await app.open([a.url])
            app.palette.push(mode: .emoji)
            settings.screenshotsEnabled = false
            app.coordinator.applySettings()
            #expect(app.palette.mode == .emoji)
            #expect(app.palette.backStack.isEmpty)
        }

        @Test("R5: opening the screen reads the folders again")
        func openingReadsAgain() async throws {
            let isDownloaded = Downloaded()
            let app = app(try downloading("a4.png", once: isDownloaded))
            await app.open([a.url])
            isDownloaded.isTrue.withLock { $0 = true }
            app.coordinator.screenOpened()
            await app.wait { app.screen.rows.count == 4 }
            #expect(app.screen.rows.first?.url.lastPathComponent == "a4.png")
        }

        // MARK: - Empty states

        @Test("E10, E21, E27, R11: each reason for an empty screen has its own words")
        func emptyStates() {
            let a = URL(filePath: "/A")
            let b = URL(filePath: "/B")
            func state(_ results: ScreenshotResults?, folders: Int = 2) -> ScreenshotEmptyState {
                ScreenshotEmptyState(results: results, folderCount: folders)
            }
            #expect(state(nil, folders: 0) == .noFolders)
            #expect(state(results([]), folders: 0) == .noFolders)
            #expect(state(nil) == .loading)
            #expect(state(results([])) == .noImages)
            #expect(state(results([], unreadable: [a])) == .noImages)
            #expect(state(results([], unreadable: [a, b])) == .unreadable)
            #expect(state(results([], query: "x", unreadable: [a, b])) == .unreadable)
            #expect(state(results([], query: "x")) == .noMatches(pendingCount: 0))
            #expect(state(results([], query: "發票", pending: 2)) == .noMatches(pendingCount: 2))
        }

        @Test("E21: ↵ without folders opens Settings")
        func noFolders() async {
            let app = app()
            await app.open([])
            #expect(app.screen.actsWithoutRows)
            app.screen.activate(at: 0)
            #expect(app.events == [.toggled, .hid, .openedSettings])
        }

        // MARK: - Selection

        @Test("E9, E23, E28: the first stays first, and any other image keeps the selection")
        func selectionFollows() {
            let old = results(["a3", "a2", "a1"])
            let newer = results(["a4", "a3", "a2", "a1"])
            func moved(_ selection: Int, _ new: ScreenshotResults) -> Int {
                ScreenshotsScreen.selection(selection, from: old, to: new, restored: nil)
            }
            #expect(moved(0, newer) == 0)
            #expect(moved(1, newer) == 2)
            #expect(moved(2, newer) == 3)
            #expect(moved(1, results(["a3", "a1"])) == 1)
            #expect(moved(2, results(["a3", "a2"])) == 1)
            #expect(moved(1, results([])) == 0)
            #expect(moved(1, results(["a2", "a3"], query: "a")) == 0)
        }

        @Test("R10: a list with nothing before it starts at the first, or where it was left")
        func selectionStarts() {
            let new = results(["a3", "a2", "a1"])
            #expect(ScreenshotsScreen.selection(2, from: nil, to: new, restored: nil) == 0)
            #expect(ScreenshotsScreen.selection(2, from: nil, to: new, restored: 1) == 1)
            #expect(ScreenshotsScreen.selection(2, from: nil, to: new, restored: 7) == 2)
        }

        @Test("E24: nothing acts while the results are for an older query")
        func staleResults() async throws {
            let app = app()
            await app.open([a.url])
            app.palette.query = "invoice"
            let screen = app.screen
            #expect(screen.rows.count == 3)
            let menu = try #require(screen.actions(at: 0))
            menu.items.forEach { $0.action() }
            screen.activate(at: 0)
            #expect(screen.secondary(at: 0))
            _ = screen.perform(.quickLook, at: 0)
            _ = screen.perform(.showInFinder, at: 0)
            for _ in 0..<20 { await Task.yield() }
            #expect(app.events == [.toggled])

            _ = await app.scenario.search("invoice")
            screen.activate(at: 0)
            await app.wait(for: .pasted)
            #expect(app.board.string(forType: .fileURL)?.hasSuffix("a3.png") == true)
        }

        @Test("The arrows move by row and by image across groups")
        func moves() async throws {
            for minute in 4...6 { try a.add("a\(minute).png", text: "", minute: minute) }
            let app = app()
            await app.open([a.url])
            #expect(app.screen.move(1, axis: .vertical, from: 1) == 5)
            #expect(app.screen.move(-1, axis: .vertical, from: 5) == 1)
            #expect(app.screen.move(1, axis: .horizontal, from: 1) == 2)
            #expect(app.screen.move(1, axis: .horizontal, from: 5) == 5)
        }

        // MARK: - Groups

        @Test("E31: images change group when the day does, and only when the screen opens")
        func groups() async {
            var today: DateBucket = .today
            var asked = 0
            let sections = ScreenshotSections { _ in
                asked += 1
                return today
            }
            let app = ScreenshotApp(
                ScreenshotScenario(in: scratch), settings: settings, in: scratch,
                preferences: preferences, sections: sections)
            await app.open([a.url])
            func titles() -> [String] { sections.sections(of: app.scenario.library.results).map(\.title) }
            #expect(titles() == [DateBucket.today.title])
            today = .yesterday
            #expect(titles() == [DateBucket.today.title])
            #expect(asked == 3)
            app.coordinator.screenOpened()
            #expect(titles() == [DateBucket.yesterday.title])
        }

        @Test("R6: browsing groups by date; searching lists everything under one title")
        func groupsWhileBrowsingOnly() {
            let sections = ScreenshotSections { $0 == .distantPast ? .earlier : .today }
            var browsing = results(["a3", "a2", "a1"]).images
            browsing[0] = ScreenshotImage(
                url: browsing[0].url, createdAt: .distantFuture, modifiedAt: .distantPast)
            func grouped(_ query: String) -> [ScreenshotSection] {
                sections.sections(
                    of: ScreenshotResults(
                        query: query, images: browsing, pendingCount: 0, unreadableFolders: []))
            }
            #expect(grouped("").map(\.title) == [DateBucket.today.title, DateBucket.earlier.title])
            #expect(grouped("").map(\.start) == [0, 1])
            #expect(grouped("").map(\.images.count) == [1, 2])
            #expect(grouped("a").map(\.title) == ["Results"])
            #expect(grouped("a").map(\.images.count) == [3])
            #expect(sections.sections(of: results([])) == [])
            #expect(sections.sections(of: nil) == [])
        }

        // MARK: - Actions

        @Test("E15, R13: ↵ pastes, ⌘↵ copies and says so")
        func pasteAndCopy() async throws {
            let data = try a.addPicture("a4.png", .png, minute: 4)
            let app = app()
            await app.open([a.url])
            app.screen.activate(at: 0)
            await app.wait(for: .pasted)
            #expect(app.events == [.toggled, .dismissedForPaste, .pasted])
            #expect(app.board.data(forType: .png) == data)

            app.board.clearContents()
            #expect(app.screen.secondary(at: 0))
            await app.wait(for: .said("Copied"))
            #expect(app.events.suffix(2) == [.hid, .said("Copied")])
            #expect(app.board.data(forType: .png) == data)
        }

        @Test("E38: with Copy chosen, ↵ copies without pasting and ⌘↵ pastes")
        func copyByDefault() async throws {
            let data = try a.addPicture("a4.png", .png, minute: 4)
            settings.screenshotDefaultAction = .copy
            let app = app()
            await app.open([a.url])
            app.screen.activate(at: 0)
            await app.wait { app.events.count >= 3 }
            #expect(app.events == [.toggled, .hid, .said("Copied")])
            #expect(app.board.data(forType: .png) == data)

            app.board.clearContents()
            #expect(app.screen.secondary(at: 0))
            await app.wait { app.events.count >= 5 }
            #expect(app.events.suffix(2) == [.dismissedForPaste, .pasted])
            #expect(app.board.data(forType: .png) == data)
        }

        @Test(
            "E39: the footer and the menu follow the default action",
            arguments: ScreenshotDefaultAction.allCases)
        func defaultActionLabels(_ action: ScreenshotDefaultAction) async throws {
            settings.screenshotDefaultAction = action
            let app = app()
            await app.open([a.url])
            let titles = action == .paste ? ["Paste", "Copy to Clipboard"] : ["Copy to Clipboard", "Paste"]
            #expect(app.screen.primaryActionTitle == titles[0])
            let menu = try #require(app.screen.actions(at: 0))
            #expect(menu.items.map(\.title) == titles + ["Quick Look", "Show in Finder"])
            #expect(menu.items.map(\.shortcut) == ["↵", "⌘↵", "⌘Y", "⌘F"])

            menu.items[0].action()
            let done: ScreenshotApp.Event = action == .paste ? .pasted : .said("Copied")
            await app.wait { app.events.count >= 3 }
            #expect(app.events.last == done)
        }

        @Test("E39: a paste named after its app stays with the paste action")
        func pasteTargetLabel() async throws {
            settings.screenshotDefaultAction = .copy
            let app = app()
            await app.open([a.url])
            app.palette.pasteTarget = PasteTarget(app: .current)
            #expect(app.screen.primaryActionTitle == "Copy to Clipboard")
            let menu = try #require(app.screen.actions(at: 0))
            #expect(menu.items[1].title == app.palette.pasteTarget?.pasteTitle)
        }

        @Test("Chat content E2, E14: Ask AI is an action only while AI is on")
        func askAI() async throws {
            let app = app()
            await app.open([a.url])
            #expect(try #require(app.screen.actions(at: 0)).items.contains { $0.title == "Ask AI" } == false)
            settings.aiEnabled = true
            let menu = try #require(app.screen.actions(at: 0))
            let titles = ["Paste", "Copy to Clipboard", "Ask AI", "Quick Look", "Show in Finder"]
            #expect(menu.items.map(\.title) == titles)
            menu.items[2].action()
            #expect(app.events == [.toggled, .asked("a3.png")])
        }

        @Test("Chat content E10, E17: while a chat picks, ↵ attaches and nothing pastes, copies or leaves")
        func pickingForAChat() async throws {
            settings.aiEnabled = true
            let app = app()
            await app.open([a.url])
            #expect(!app.screen.tab(at: 0, backwards: false))
            _ = app.palette.beginChatPick()
            let screen = app.screen
            #expect(screen.primaryActionTitle == "Attach to Chat")
            let menu = try #require(screen.actions(at: 0))
            #expect(menu.items.map(\.title) == ["Attach to Chat", "Quick Look", "Show in Finder"])
            #expect(screen.secondary(at: 0))
            #expect(screen.tab(at: 0, backwards: false))
            for _ in 0..<20 { await Task.yield() }
            #expect(app.events == [.toggled])
            screen.activate(at: 0)
            menu.items[0].action()
            #expect(app.events == [.toggled, .attached("a3.png"), .attached("a3.png")])
            #expect(app.palette.chatPick != nil)

            app.palette.query = "invoice"
            screen.activate(at: 0)
            #expect(app.events.count == 3, "the results are for an older query")
        }

        @Test("E17: every action on a deleted file says it is gone and nothing else")
        func missingFile() async throws {
            let app = app()
            await app.open([a.url])
            let image = try app.image("a3.png")
            try a.remove("a3.png")
            let count = app.board.changeCount
            let gone = ScreenshotApp.Event.said("That file has moved or been deleted.")
            app.coordinator.paste(image)
            await app.wait(for: gone)
            #expect(app.events == [.toggled, .dismissedForPaste, gone])
            app.coordinator.copy(image)
            await app.wait { app.events.count >= 5 }
            #expect(app.events.suffix(2) == [.hid, gone])
            app.coordinator.toggleQuickLook(image)
            app.coordinator.showInFinder(image)
            #expect(app.events.suffix(2) == [gone, gone])
            #expect(app.board.changeCount == count)
        }

        @Test("R15: ⌘Y previews and ⌘F shows in Finder, leaving the pasteboard alone")
        func previewAndReveal() async {
            let app = app()
            await app.open([a.url])
            let count = app.board.changeCount
            #expect(app.screen.perform(.quickLook, at: 0))
            #expect(app.screen.perform(.showInFinder, at: 1))
            #expect(!app.screen.perform(.edit, at: 0))
            #expect(app.events == [.toggled, .previewed("a3.png"), .hid, .revealed("a2.png")])
            #expect(app.board.changeCount == count)
        }

        @Test("E26: a newer copy wins over a slower paste", arguments: [false, true])
        func newerActionWins(slowerLast: Bool) async throws {
            let gate = RecognitionGate()
            let held = slowerLast ? "a2.png" : "a3.png"
            let app = app(write: { url, board in
                if url.lastPathComponent == held { await gate.pass() }
                return await ScreenshotPasteboard.write(url, to: board)
            })
            await app.open([a.url])
            let first = try app.image("a3.png")
            let second = try app.image("a2.png")
            app.coordinator.paste(first)
            app.coordinator.copy(second)
            await gate.waitUntilStarted()
            if !slowerLast { await app.wait(for: .said("Copied")) }
            gate.release()
            await app.wait(for: .said("Copied"))
            for _ in 0..<50 { await Task.yield() }
            #expect(app.board.string(forType: .fileURL)?.hasSuffix("a2.png") == true)
            #expect(!app.events.contains(.pasted))
        }

        // MARK: - Mounted

        private struct Host: View {
            let app: ScreenshotApp
            let moved: (Bool) -> Void

            var body: some View {
                Color.clear
                    .modifier(
                        ScreenshotsPaletteObserver(
                            library: app.scenario.library, coordinator: app.coordinator,
                            resultsChanged: moved)
                    )
                    .environment(app.palette)
            }
        }

        @Test("E9, E10, E24: the mounted palette searches as it is typed in and keeps the selection")
        func observer() async throws {
            let app = app()
            let mounted = MountedView(Host(app: app) { _ in }, height: 100)
            await app.open([a.url])
            await app.wait(step: mounted.render) { app.screen.rows.count == 3 }
            for _ in 0..<5 { mounted.render() }
            app.palette.selection = 1
            try a.add("a4.png", text: "", minute: 4)
            app.coordinator.screenOpened()
            await app.wait(step: mounted.render) { app.palette.selection == 2 }
            #expect(app.screen.rows[2].url.lastPathComponent == "a2.png")

            app.palette.query = "invoice"
            await app.wait(step: mounted.render) { app.screen.rows.count == 1 && app.palette.selection == 0 }
            #expect(app.screen.rows[0].url.lastPathComponent == "a3.png")

            app.palette.prepare(mode: .launcher)
            await app.wait(step: mounted.render) { app.scenario.library.results?.query == "" }
        }

        @Test("R5: going back to the screen reads the folders again")
        func goingBackReadsAgain() async throws {
            let isDownloaded = Downloaded()
            let app = app(try downloading("a4.png", once: isDownloaded))
            let mounted = MountedView(Host(app: app) { _ in }, height: 100)
            await app.open([a.url])
            app.palette.push(mode: .emoji)
            mounted.render()
            isDownloaded.isTrue.withLock { $0 = true }
            _ = app.palette.pop()
            await app.wait(step: mounted.render) { app.screen.rows.count == 4 }
        }

        @Test("E12: a rewritten image gets a new thumbnail")
        func thumbnailFollowsFile() async throws {
            try a.addPicture("a4.png", .png, minute: 4)
            let app = app()
            await app.open([a.url])
            let thumbnails = app.coordinator.thumbnails
            let before = try app.image("a4.png")
            let first = try #require(await thumbnails.load(before, maxPixel: 200))
            #expect(first.size.width > first.size.height)
            #expect(thumbnails.cached(before, maxPixel: 200) === first)

            try a.remove("a4.png")
            try a.addPicture("a4.png", .png, minute: 5, width: 32, height: 64)
            await app.scenario.refresh()
            let after = try app.image("a4.png")
            #expect(after != before)
            #expect(thumbnails.cached(after, maxPixel: 200) == nil)
            let second = try #require(await thumbnails.load(after, maxPixel: 200))
            #expect(second.size.width < second.size.height)
            #expect(thumbnails.cached(after, maxPixel: 200) === second)
        }

        @Test("R5: a slow thumbnail of the old file never stands in for the new one")
        func lateThumbnail() async throws {
            try a.addPicture("a4.png", .png, minute: 4)
            let gate = RecognitionGate()
            var renders = 0
            let thumbnails = ScreenshotThumbnails { url, maxPixel in
                renders += 1
                if renders == 1 { await gate.pass() }
                return await FilePreviewThumbnail.loadAsync(url, maxPixel: maxPixel)
            }
            let file = a.url.appending(path: "a4.png")
            let before = ScreenshotImage(url: file, createdAt: .distantPast, modifiedAt: .distantPast)
            let after = ScreenshotImage(url: file, createdAt: .distantPast, modifiedAt: .now)
            let late = Task { await thumbnails.load(before, maxPixel: 200) }
            await gate.waitUntilStarted()
            #expect(await thumbnails.load(after, maxPixel: 200) != nil)
            gate.release()
            #expect(await late.value == nil)
            #expect(thumbnails.cached(after, maxPixel: 200) == nil)
        }

        private struct Screen: View {
            let app: ScreenshotApp
            var body: some View {
                app.screen.body(selection: 0, scroll: ScrollIntent(kind: .top)).environment(app.palette)
            }
        }

        /// Where the pictures' red half is drawn. The window takes its screen's color space, and a wide
        /// gamut one turns their red into about 0.94, 0.34, 0.19, so only its lead over the others counts.
        private func red(in mounted: MountedView) -> CGRect {
            let view = mounted.hosting
            guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return .null }
            view.cacheDisplay(in: view.bounds, to: image)
            var result = CGRect.null
            for y in 0..<image.pixelsHigh {
                for x in 0..<image.pixelsWide {
                    if let color = image.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                        color.redComponent - max(color.greenComponent, color.blueComponent) > 0.4
                    {
                        result = result.union(CGRect(x: x, y: y, width: 1, height: 1))
                    }
                }
            }
            return result
        }

        @Test("E12: a rewritten image redraws in the open grid")
        func openGridFollowsFile() async throws {
            let folder = try ScreenshotFolder(scratch.url.appending(path: "B"))
            try folder.addPicture("b.png", .png, minute: 1, width: 640, height: 320)
            let app = app()
            await app.open([folder.url])
            let mounted = MountedView(Screen(app: app), height: 160)
            await app.wait(step: mounted.render) { !red(in: mounted).isNull }
            let before = red(in: mounted)
            #expect(before.width >= before.height)

            try folder.remove("b.png")
            try folder.addPicture("b.png", .png, minute: 2, width: 320, height: 640)
            await app.scenario.refresh()
            await app.wait(step: mounted.render) {
                let now = red(in: mounted)
                return now.height > now.width * 2
            }
        }

        @Test("R9, E10: images still to be read are counted beside the results and under no results")
        func pendingNotes() async throws {
            let gate = RecognitionGate()
            let scenario = ScreenshotScenario(
                in: scratch,
                recognizer: ScriptedRecognizer { url, _ in
                    if url.lastPathComponent == "a2.png" { await gate.pass() }
                    return try String(contentsOf: url, encoding: .utf8)
                })
            let app = app(scenario)
            settings.screenshotsEnabled = true
            settings.screenshotFolders = [a.url.path]
            app.coordinator.applySettings()
            app.coordinator.show()
            await gate.waitUntilStarted()
            await scenario.waitForResults { $0.pendingCount == 2 }
            #expect(app.screen.pendingNote == nil)
            scenario.library.search("invoice")
            await scenario.waitForResults { $0.query == "invoice" }
            #expect(app.screen.rows.count == 1)
            #expect(app.screen.pendingNote == "2 images not recognized yet")
            let noted = titleWidth(of: app)
            scenario.library.search("發票")
            await scenario.waitForResults { $0.query == "發票" }
            #expect(app.screen.rows.isEmpty)
            #expect(
                ScreenshotEmptyState(results: scenario.library.results, folderCount: 1)
                    == .noMatches(pendingCount: 2))

            gate.release()
            await scenario.library.waitUntilSettled()
            #expect(app.screen.rows.map(\.url.lastPathComponent) == ["a2.png"])
            #expect(app.screen.pendingNote == nil)
            #expect(await scenario.search("invoice") == ["a3.png"])
            #expect(noted > titleWidth(of: app) + 50)
        }

        /// How far right the first section's title row is drawn.
        private func titleWidth(of app: ScreenshotApp) -> CGFloat {
            let view = MountedView(Screen(app: app).environment(\.colorScheme, .dark), height: 160).hosting
            let row = NSRect(x: 0, y: view.isFlipped ? 0 : view.bounds.height - 20, width: 300, height: 20)
            guard let image = view.bitmapImageRepForCachingDisplay(in: row) else { return 0 }
            view.cacheDisplay(in: row, to: image)
            let drawn = (0..<image.pixelsWide).last { x in
                (0..<image.pixelsHigh).contains { (image.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.2 }
            }
            return CGFloat(drawn ?? 0) * row.width / CGFloat(image.pixelsWide)
        }

        @Test(
            "A row that scrolled away keeps no thumbnail, drawn before or arriving after",
            arguments: [true, false])
        func scrolledAway(isDrawnFirst: Bool) async throws {
            let folder = try ScreenshotFolder(scratch.url.appending(path: "B"))
            for minute in 1...120 { try folder.addPicture("a\(minute).png", .png, minute: minute) }
            let renderer = HeldRenderer()
            renderer.isReleased = isDrawnFirst
            let thumbnails = ScreenshotThumbnails { await renderer.render($0, maxPixel: $1) }
            let app = app()
            await app.open([folder.url])
            let grid = ScreenshotGridView(
                sections: app.coordinator.sections.sections(of: app.scenario.library.results),
                pendingNote: nil, selection: 0, thumbnails: thumbnails, scroll: ScrollIntent(kind: .top),
                onSelect: { _ in }, onActivate: {}, onActions: { _ in })
            let mounted = MountedView(grid.environment(app.palette), height: 200)
            await app.wait(step: mounted.render) {
                (isDrawnFirst ? renderer.finished : renderer.asked).contains("a120.png")
            }
            let scroll = try #require(mounted.views(ofType: NSScrollView.self).first)
            await app.wait(
                step: {
                    // A lazy stack learns its own height as it goes.
                    let bottom = (scroll.documentView?.frame.height ?? 0) - scroll.contentSize.height
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: bottom))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    mounted.render()
                }, until: { renderer.asked.contains("a1.png") })

            renderer.isReleased = true
            await app.wait(step: mounted.render) { renderer.finished.isSuperset(of: ["a120.png", "a1.png"]) }
            for _ in 0..<20 {
                mounted.render()
                await Task.yield()
            }
            FilePreviewThumbnail.purgePreviews()
            #expect(renderer.isAlive("a1.png"))
            #expect(!renderer.isAlive("a120.png"))
        }

        @Test("E10: an empty search says how many images are still to be read")
        func emptyNote() {
            func height(_ pending: Int) -> CGFloat {
                MountedView(
                    ScreenshotsEmptyView(state: .noMatches(pendingCount: pending))
                        .environment(\.colorScheme, .dark), height: 300
                ).inkBounds().height
            }
            #expect(height(2) > height(0) + 10)
        }

        @Test("E1, E5: images come newest first, and a search with no match still draws a reason")
        func rendered() async {
            let app = app()
            await app.open([a.url])
            func ink() -> CGRect {
                MountedView(
                    app.screen.body(selection: 0, scroll: ScrollIntent(kind: .top))
                        .environment(app.palette), height: 300
                ).inkBounds()
            }
            #expect(app.screen.rows.map(\.url.lastPathComponent) == ["a3.png", "a2.png", "a1.png"])
            #expect(!ink().isNull)
            _ = await app.scenario.search("發票 9999")
            #expect(app.screen.rows.isEmpty)
            #expect(!ink().isNull)
        }
    }
}
