import SwiftUI
import Testing

@testable import Tinycast

extension ScreenshotSuite {
    @MainActor
    @Suite("Preview", .timeLimit(.minutes(1)))
    struct ScreenshotPreviewTests {
        private let scratch: ScratchDirectory
        private let preferences: ScratchDefaults
        private let settings: AppSettings
        private let a: ScreenshotFolder

        init() throws {
            scratch = try ScratchDirectory("screenshots-preview")
            preferences = try ScratchDefaults("screenshots-preview")
            settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            a = try .sample(at: scratch.url.appending(path: "A", directoryHint: .isDirectory))
        }

        private func app() -> ScreenshotApp {
            ScreenshotApp(
                ScreenshotScenario(in: scratch), settings: settings, in: scratch, preferences: preferences)
        }

        /// What an arrow key does in the palette.
        private func press(_ delta: Int, in app: ScreenshotApp) throws {
            app.palette.selection = try #require(
                app.screen.move(delta, axis: .horizontal, from: app.palette.selection))
        }

        private func search(_ query: String, in app: ScreenshotApp) async {
            app.palette.query = query
            _ = await app.scenario.search(query)
        }

        @Test("E32: Space previews the selected image, and Space again closes it", arguments: ["", "  "])
        func whileBrowsing(_ query: String) async {
            let app = app()
            await app.open([a.url])
            app.palette.query = query
            #expect(app.coordinator.handleSpace(isRepeat: false))
            #expect(app.coordinator.handleSpace(isRepeat: false))
            #expect(app.events == [.toggled, .previewed("a3.png"), .closedPreview])
        }

        @Test("R26: holding Space counts once, whether it opened or closed the preview")
        func held() async {
            let app = app()
            await app.open([a.url])
            #expect(app.coordinator.handleSpace(isRepeat: true))
            #expect(app.previewed == nil)
            #expect(app.coordinator.handleSpace(isRepeat: false))
            #expect(app.coordinator.handleSpace(isRepeat: true))
            #expect(app.previewed != nil)
        }

        @Test("E33: Space while typing a search types a space")
        func whileTyping() async {
            let app = app()
            await app.open([a.url])
            await search("發票", in: app)
            #expect(app.screen.rows.count == 1)
            #expect(!app.coordinator.handleSpace(isRepeat: false))
            #expect(app.events == [.toggled])
        }

        @Test("E34: an image picked by hand is previewed until the search changes", arguments: [false, true])
        func afterPicking(byMouse: Bool) async throws {
            let app = app()
            await app.open([a.url])
            await search("a", in: app)
            if byMouse { app.screen.select(1) } else { try press(1, in: app) }
            #expect(app.coordinator.handleSpace(isRepeat: false))
            #expect(app.previewed?.lastPathComponent == "a2.png")
            #expect(app.coordinator.handleSpace(isRepeat: false))
            await search("a2", in: app)
            #expect(!app.coordinator.handleSpace(isRepeat: false))
            await search("a", in: app)
            #expect(!app.coordinator.handleSpace(isRepeat: false))
        }

        @Test("R26: an arrow pressed on the older results picks nothing in the new ones")
        func pickedTooEarly() async throws {
            let app = app()
            await app.open([a.url])
            app.palette.query = "a"
            #expect(!app.coordinator.handleSpace(isRepeat: false))
            try press(1, in: app)
            _ = await app.scenario.search("a")
            #expect(!app.coordinator.handleSpace(isRepeat: false))
        }

        @Test("R26: ←→ in the text of a search with one result pick nothing, ↑↓ pick it")
        func oneResult() async {
            let app = app()
            await app.open([a.url])
            await search("a2", in: app)
            #expect(app.screen.move(-1, axis: .horizontal, from: 0) == nil)
            #expect(!app.coordinator.handleSpace(isRepeat: false))
            _ = app.screen.move(1, axis: .vertical, from: 0)
            #expect(app.coordinator.handleSpace(isRepeat: false))
        }

        @Test("R26: ↓ on no results does not pick the image that turns up later")
        func pickedNothing() async throws {
            let app = app()
            await app.open([a.url])
            await search("zz", in: app)
            _ = app.screen.move(1, axis: .vertical, from: 0)
            try a.add("zz9.png", text: "", minute: 4)
            app.coordinator.screenOpened()
            await app.wait { app.screen.rows.count == 1 }
            #expect(!app.coordinator.handleSpace(isRepeat: false))
        }

        @Test("R26: Space held past closing the preview types nothing", arguments: [false, true])
        func heldWhileSearching(closedByPanel: Bool) async throws {
            let app = app()
            await app.open([a.url])
            await search("a", in: app)
            #expect(!app.coordinator.handleSpace(isRepeat: false))
            #expect(!app.coordinator.handleSpace(isRepeat: true))
            app.coordinator.toggleQuickLook(try app.image("a3.png"))
            // The system panel answers its own Space, and only the repeats reach the palette.
            if closedByPanel {
                app.closePreview()
            } else {
                #expect(app.coordinator.handleSpace(isRepeat: false))
            }
            #expect(app.previewed == nil)
            #expect(app.coordinator.handleSpace(isRepeat: true))
            #expect(!app.coordinator.handleSpace(isRepeat: false))
        }

        @Test("R27: Esc in the palette closes the preview before anything else")
        func escape() async {
            let app = app()
            await app.open([a.url])
            #expect(!app.coordinator.closePreview())
            #expect(app.coordinator.handleSpace(isRepeat: false))
            #expect(app.coordinator.closePreview())
            #expect(app.events.last == .closedPreview)
            #expect(app.coordinator.handleSpace(isRepeat: false))
            app.palette.push(mode: .emoji)
            #expect(!app.coordinator.closePreview())
        }

        @Test("R26: with no image, or on another screen, Space is typed")
        func nothingToPreview() async {
            let app = app()
            await app.open([])
            #expect(!app.coordinator.handleSpace(isRepeat: false))
            await app.open([a.url])
            app.palette.push(mode: .emoji)
            #expect(!app.coordinator.handleSpace(isRepeat: false))
            #expect(!app.coordinator.movePreview(1, axis: .horizontal))
        }

        @Test("E35: arrows in the preview move the selection, and ↵ then pastes what was shown")
        func arrowsInPreview() async throws {
            let app = app()
            let mounted = MountedView(Host(app: app), height: 100)
            await app.open([a.url])
            for _ in 0..<5 { mounted.render() }
            #expect(!app.coordinator.movePreview(1, axis: .horizontal))
            #expect(app.palette.selection == 0)
            #expect(app.coordinator.handleSpace(isRepeat: false))
            #expect(app.coordinator.movePreview(1, axis: .horizontal))
            await app.wait(step: mounted.render) { app.previewed?.lastPathComponent == "a2.png" }
            #expect(app.palette.selection == 1)
            #expect(app.coordinator.handleSpace(isRepeat: false))
            #expect(app.previewed == nil)
            app.screen.activate(at: app.palette.selection)
            await app.wait(for: .pasted)
            #expect(app.board.string(forType: .fileURL)?.hasSuffix("a2.png") == true)
        }

        @Test("E36: a new image leaves the previewed one alone; a deleted one hands over")
        func listChanges() async throws {
            let app = app()
            let mounted = MountedView(Host(app: app), height: 100)
            await app.open([a.url])
            for _ in 0..<5 { mounted.render() }
            #expect(app.coordinator.handleSpace(isRepeat: false))
            try a.add("a4.png", text: "", minute: 4)
            app.coordinator.screenOpened()
            await app.wait(step: mounted.render) { app.palette.selection == 1 }
            for _ in 0..<5 { mounted.render() }
            #expect(app.events == [.toggled, .previewed("a3.png")])

            try a.remove("a3.png")
            app.coordinator.screenOpened()
            await app.wait(step: mounted.render) { app.previewed?.lastPathComponent == "a2.png" }
            #expect(app.coordinator.selectedImage?.url == app.previewed)

            for name in ["a1.png", "a2.png", "a4.png"] { try a.remove(name) }
            app.coordinator.screenOpened()
            await app.wait(step: mounted.render) { app.previewed == nil }
        }

        @Test("R27: a new search and leaving the screen close the preview", arguments: [false, true])
        func closes(byLeaving: Bool) async {
            let app = app()
            let mounted = MountedView(Host(app: app), height: 100)
            await app.open([a.url])
            for _ in 0..<5 { mounted.render() }
            #expect(app.coordinator.handleSpace(isRepeat: false))
            if byLeaving { app.palette.push(mode: .emoji) } else { app.palette.query = "a" }
            await app.wait(step: mounted.render) { app.previewed == nil }
            #expect(app.events == [.toggled, .previewed("a3.png"), .closedPreview])
        }

        private struct Host: View {
            let app: ScreenshotApp

            var body: some View {
                Color.clear
                    .modifier(
                        ScreenshotsPaletteObserver(
                            library: app.scenario.library, coordinator: app.coordinator,
                            resultsChanged: { _ in })
                    )
                    .environment(app.palette)
            }
        }
    }
}
