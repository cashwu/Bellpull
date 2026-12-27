import AppKit

@MainActor
final class ScreenshotCoordinator {
    /// What it asks of the rest of the app.
    @MainActor
    struct Host {
        var toggleScreen: @MainActor () -> Void
        var openSettings: @MainActor () -> Void
        var hidePalette: @MainActor () -> Void
        /// Hides the palette and returns the app to paste into.
        var dismissForPaste: @MainActor () -> InjectionTarget?
        var pasteContents: @MainActor (InjectionTarget?) -> Void
        var quickLook: @MainActor (URL) -> Void
        var showInFinder: @MainActor (URL) -> Void
        var showMessage: @MainActor (String, DialogTone) -> Void
    }

    typealias Write = @MainActor (URL, NSPasteboard) async -> ScreenshotPasteboard.Outcome

    let sections: ScreenshotSections
    let thumbnails = ScreenshotThumbnails()

    private let settings: AppSettings
    private let library: ScreenshotLibrary
    private let appIndex: AppIndex
    private let palette: PaletteState
    private let host: Host
    private let pasteboard: NSPasteboard
    private let write: Write
    /// One paste or copy at a time: a newer one cancels an older one still reading its image.
    private var writeTask: Task<Void, Never>?

    init(
        settings: AppSettings, library: ScreenshotLibrary, appIndex: AppIndex, palette: PaletteState,
        host: Host, sections: ScreenshotSections = ScreenshotSections(), pasteboard: NSPasteboard = .general,
        write: @escaping Write = { await ScreenshotPasteboard.write($0, to: $1) }
    ) {
        self.settings = settings
        self.library = library
        self.appIndex = appIndex
        self.palette = palette
        self.host = host
        self.sections = sections
        self.pasteboard = pasteboard
        self.write = write
    }

    /// The chosen folders that name one, each once.
    var folders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ScreenshotFolderSetting.normalize(settings.screenshotFolders, homeDirectory: home)
            .compactMap { ScreenshotFolderSetting.url(for: $0, homeDirectory: home) }
    }

    /// Shows or hides the command, and reads the chosen folders or drops the text recognized in them.
    func applySettings() {
        let isOn = settings.screenshotsEnabled
        appIndex.setCommandsVisible([.searchScreenshots], isOn)
        if !isOn { palette.removeScreen(.screenshots) }
        library.apply(folders: isOn ? folders : nil)
    }

    func show() {
        guard settings.screenshotsEnabled else { return }
        host.toggleScreen()
    }

    /// Every time the screen comes up, one restored as it was left included.
    func screenOpened() {
        sections.invalidate()
        library.refresh()
    }

    func openSettings() {
        host.hidePalette()
        host.openSettings()
    }

    func paste(_ image: ScreenshotImage) {
        let target = host.dismissForPaste()
        put(image) { [host] in host.pasteContents(target) }
    }

    func copy(_ image: ScreenshotImage) {
        host.hidePalette()
        put(image) { [host] in host.showMessage(String(localized: "Copied"), .success) }
    }

    func toggleQuickLook(_ image: ScreenshotImage) {
        guard exists(image) else { return }
        host.quickLook(image.url)
    }

    func showInFinder(_ image: ScreenshotImage) {
        guard exists(image) else { return }
        host.hidePalette()
        host.showInFinder(image.url)
    }

    private func put(_ image: ScreenshotImage, then finish: @escaping @MainActor () -> Void) {
        writeTask?.cancel()
        writeTask = Task { [weak self, write, pasteboard] in
            let outcome = await write(image.url, pasteboard)
            guard !Task.isCancelled else { return }
            switch outcome {
            case .written: finish()
            case .missing: self?.reportMissing()
            case .superseded: break
            }
        }
    }

    private func exists(_ image: ScreenshotImage) -> Bool {
        if FileManager.default.fileExists(atPath: image.url.path) { return true }
        reportMissing()
        return false
    }

    private func reportMissing() {
        host.showMessage(String(localized: "That file has moved or been deleted."), .danger)
    }
}

extension ScreenshotCoordinator.Host {
    init(core: AppCore, windowController: PaletteWindowController) {
        self.init(
            toggleScreen: { [unowned core] in core.paletteCoordinator.togglePalette(mode: .screenshots) },
            openSettings: { [unowned core] in
                core.settingsCoordinator.showSettings(
                    tab: .screenshots, revealing: .section(.screenshotsFolders))
            },
            hidePalette: { [unowned core] in core.paletteCoordinator.hidePalette(restoreFocus: false) },
            dismissForPaste: { [unowned core] in core.paletteCoordinator.dismissForPaste() },
            pasteContents: { Paster.pasteContents(into: $0) },
            quickLook: { [unowned windowController] in windowController.quickLook.toggle($0) },
            showInFinder: { AppLauncher.showInFinder($0) },
            showMessage: { [unowned core] in core.showMessage($0, tone: $1) })
    }
}
