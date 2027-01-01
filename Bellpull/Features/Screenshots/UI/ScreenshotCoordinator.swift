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
        /// Opens the preview on a file, or closes the one already on it.
        var quickLook: @MainActor (URL) -> Void
        /// What the open preview shows.
        var previewed: @MainActor () -> URL?
        /// Moves the open preview to another file, or closes it.
        var followPreview: @MainActor (URL?) -> Void
        var showInFinder: @MainActor (URL) -> Void
        /// Takes the image to a new chat.
        var askAI: @MainActor (ScreenshotImage) -> Void
        /// Takes it to the chat the screen was opened for.
        var attach: @MainActor (ScreenshotImage) -> Void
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
    /// The query, by generation, under which an image was last picked by hand.
    private var pickedGeneration: UInt64?
    /// Whether the Space being held is one that types.
    private var isTypingSpace = false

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

    /// What ↵ does; ⌘↵ does its alternate.
    var defaultAction: ScreenshotDefaultAction { settings.screenshotDefaultAction }

    func perform(_ action: ScreenshotDefaultAction, on image: ScreenshotImage) {
        switch action {
        case .paste: paste(image)
        case .copy: copy(image)
        }
    }

    func paste(_ image: ScreenshotImage) {
        let target = host.dismissForPaste()
        put(image) { [host] in host.pasteContents(target) }
    }

    func copy(_ image: ScreenshotImage) {
        host.hidePalette()
        put(image) { [host] in host.showMessage(String(localized: "Copied"), .success) }
    }

    var offersAskAI: Bool { settings.aiEnabled && !isPicking }

    /// Whether the screen is open only to choose an image for a chat.
    var isPicking: Bool { palette.chatPick != nil }

    func askAI(_ image: ScreenshotImage) { host.askAI(image) }

    func attach(_ image: ScreenshotImage) { host.attach(image) }

    func toggleQuickLook(_ image: ScreenshotImage) {
        guard exists(image) else { return }
        isTypingSpace = false
        host.quickLook(image.url)
    }

    func showInFinder(_ image: ScreenshotImage) {
        guard exists(image) else { return }
        host.hidePalette()
        host.showInFinder(image.url)
    }

    // MARK: - Space and the open preview

    var isPreviewing: Bool { host.previewed() != nil }

    /// The list stays up while the next one is searched for, and must not be acted on.
    var isCurrent: Bool { library.results?.query == ScreenshotQuery(palette.query).text }

    /// Nil off this screen too.
    var selectedImage: ScreenshotImage? {
        guard palette.mode == .screenshots, isCurrent, let images = library.results?.images,
            images.indices.contains(palette.selection)
        else { return nil }
        return images[palette.selection]
    }

    /// An arrow or a click chose the image, so Space previews it until the query changes.
    func notePicked() {
        if selectedImage != nil { pickedGeneration = palette.queryGeneration }
    }

    /// False when the key should type a space.
    func handleSpace(isRepeat: Bool) -> Bool {
        guard palette.mode == .screenshots else { return false }
        if isRepeat { return !isTypingSpace }
        isTypingSpace = false
        if let previewed = host.previewed() {
            host.quickLook(previewed)
            return true
        }
        let isBrowsing = ScreenshotQuery(palette.query).text.isEmpty
        guard isBrowsing || pickedGeneration == palette.queryGeneration, let image = selectedImage
        else {
            isTypingSpace = true
            return false
        }
        toggleQuickLook(image)
        return true
    }

    /// Esc. False when there is no preview to close.
    func closePreview() -> Bool {
        guard palette.mode == .screenshots, isPreviewing else { return false }
        host.followPreview(nil)
        return true
    }

    /// Where an arrow key lands from `selection`.
    func selection(movedBy delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        switch axis {
        case .vertical:
            let geometry = PaletteGridGeometry(
                counts: sections.sections(of: library.results).map(\.images.count),
                columns: ScreenshotsScreen.columns)
            return delta > 0 ? geometry.down(from: selection) : geometry.up(from: selection)
        case .horizontal:
            return EmojiGridGeometry.horizontalMove(
                from: selection, by: delta, count: library.results?.images.count ?? 0)
        }
    }

    /// An arrow pressed in the preview. False when the preview is not this screen's.
    func movePreview(_ delta: Int, axis: PaletteAxis) -> Bool {
        guard palette.mode == .screenshots, isPreviewing else { return false }
        if let next = selection(movedBy: delta, axis: axis, from: palette.selection) {
            palette.selection = next
        }
        notePicked()
        return true
    }

    /// Puts the open preview on the selected image, or closes it when there is none.
    func followPreview() {
        host.followPreview(selectedImage?.url)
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
            previewed: { [unowned windowController] in windowController.quickLook.previewedURL },
            followPreview: { [unowned windowController] in windowController.quickLook.follow($0) },
            showInFinder: { AppLauncher.showInFinder($0) },
            askAI: { [unowned core] in core.chatContentCoordinator.ask(.screenshot($0)) },
            attach: { [unowned core] in core.chatContentCoordinator.attach(.screenshot($0)) },
            showMessage: { [unowned core] in core.showMessage($0, tone: $1) })
    }
}
