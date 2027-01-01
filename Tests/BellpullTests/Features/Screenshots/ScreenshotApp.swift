import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Bellpull

/// The screen with everything around it recorded instead of done.
@MainActor
final class ScreenshotApp {
    enum Event: Equatable {
        case toggled, openedSettings, hid, dismissedForPaste, pasted
        case previewed(String), closedPreview, revealed(String)
        case said(String)
        case asked(String), attached(String)
    }

    let settings: AppSettings
    let palette = PaletteState()
    let board = NSPasteboard.withUniqueName()
    let index: AppIndex
    let scenario: ScreenshotScenario
    private(set) var coordinator: ScreenshotCoordinator!
    private(set) var events: [Event] = []
    /// What the preview shows, as the real panel keeps it.
    private(set) var previewed: URL?

    init(
        _ scenario: ScreenshotScenario, settings: AppSettings, in scratch: ScratchDirectory,
        preferences: ScratchDefaults, sections: ScreenshotSections = ScreenshotSections(),
        write: @escaping ScreenshotCoordinator.Write = { await ScreenshotPasteboard.write($0, to: $1) }
    ) {
        self.scenario = scenario
        self.settings = settings
        index = AppIndex(
            ranking: LauncherRankingStore(fileURL: scratch.url.appending(path: "ranking.json")),
            aliases: AliasStore(defaults: preferences.defaults))
        index.setWindowCommandsVisible(true)
        coordinator = ScreenshotCoordinator(
            settings: settings, library: scenario.library, appIndex: index, palette: palette,
            host: ScreenshotCoordinator.Host(
                toggleScreen: { [unowned self] in
                    events.append(.toggled)
                    palette.prepare(mode: .screenshots)
                },
                openSettings: { [unowned self] in events.append(.openedSettings) },
                hidePalette: { [unowned self] in events.append(.hid) },
                dismissForPaste: { [unowned self] in
                    events.append(.dismissedForPaste)
                    return nil
                },
                pasteContents: { [unowned self] _ in events.append(.pasted) },
                quickLook: { [unowned self] in show($0 == previewed ? nil : $0) },
                previewed: { [unowned self] in previewed },
                followPreview: { [unowned self] in
                    if previewed != nil, previewed != $0 { show($0) }
                },
                showInFinder: { [unowned self] in events.append(.revealed($0.lastPathComponent)) },
                askAI: { [unowned self] in events.append(.asked($0.url.lastPathComponent)) },
                attach: { [unowned self] in events.append(.attached($0.url.lastPathComponent)) },
                showMessage: { [unowned self] text, _ in events.append(.said(text)) }),
            sections: sections, pasteboard: board, write: write)
    }

    /// What the system panel does by itself.
    func closePreview() { show(nil) }

    private func show(_ url: URL?) {
        previewed = url
        events.append(url.map { .previewed($0.lastPathComponent) } ?? .closedPreview)
    }

    isolated deinit { board.releaseGlobally() }

    var screen: ScreenshotsScreen {
        ScreenshotsScreen(
            library: scenario.library, coordinator: coordinator, vm: palette, openActions: {})
    }

    var listsCommand: Bool { index.apps.contains { $0.id == CommandID.searchScreenshots.rawValue } }

    /// Turns the feature on over `folders` and opens the screen on what they hold.
    func open(_ folders: [URL]) async {
        settings.screenshotsEnabled = true
        settings.screenshotFolders = folders.map(\.path)
        coordinator.applySettings()
        coordinator.show()
        await scenario.library.waitUntilSettled()
    }

    func image(_ name: String) throws -> ScreenshotImage {
        try #require(screen.rows.first { $0.url.lastPathComponent == name })
    }

    func wait(for event: Event, sourceLocation: SourceLocation = #_sourceLocation) async {
        await wait(sourceLocation: sourceLocation) { events.contains(event) }
    }

    /// Calls `step` until `condition` holds; a condition that never does fails instead of hanging.
    func wait(
        sourceLocation: SourceLocation = #_sourceLocation, step: () -> Void = {},
        until condition: () -> Bool
    ) async {
        let deadline = ContinuousClock.now + .seconds(10)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                Issue.record("Never happened; events: \(events)", sourceLocation: sourceLocation)
                return
            }
            step()
            await Task.yield()
        }
    }
}

extension ScreenshotFolder {
    /// A picture, red on the left half and blue on the right.
    @discardableResult
    func addPicture(
        _ name: String, _ type: UTType, minute: Int, width: Int = 64, height: Int = 32,
        orientation: CGImagePropertyOrientation = .up
    ) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: width / 2, y: 0, width: width / 2, height: height))
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination, try #require(context.makeImage()),
            [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        let file = try add(name, text: "", minute: minute)
        let date = try #require(
            FileManager.default.attributesOfItem(atPath: file.path)[.creationDate] as? Date)
        try (data as Data).write(to: file)
        try FileManager.default.setAttributes(
            [.creationDate: date, .modificationDate: date], ofItemAtPath: file.path)
        return data as Data
    }
}
