import SwiftUI

/// The chosen folders' images as a grid, newest first, found by name or by the text in them.
struct ScreenshotsScreen: PaletteScreen {
    static let columns = 4

    let library: ScreenshotLibrary
    let coordinator: ScreenshotCoordinator
    let vm: PaletteState
    let openActions: () -> Void

    var rows: [ScreenshotImage] { library.results?.images ?? [] }

    private var hasNoFolders: Bool { coordinator.folders.isEmpty }

    /// ↵ on the hint opens the page that can fix it.
    var actsWithoutRows: Bool { hasNoFolders }

    var primaryActionTitle: String {
        if hasNoFolders { return String(localized: "Open Settings") }
        if coordinator.isPicking { return PopoverMenuItem.attachToChatTitle }
        return coordinator.defaultAction.title(pastingInto: vm.pasteTarget)
    }

    private func image(at selection: Int) -> ScreenshotImage? {
        let rows = rows
        return rows.indices.contains(selection) ? rows[selection] : nil
    }

    func hasActions(at selection: Int) -> Bool { image(at: selection) != nil }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let image = image(at: selection) else { return nil }
        return PopoverMenuContent(
            header: image.url.lastPathComponent,
            items: mainItems(for: image) + [
                PopoverMenuItem(
                    title: String(localized: "Quick Look"), systemImage: "eye", startsSection: true,
                    shortcut: "⌘Y"
                ) { act(on: image, coordinator.toggleQuickLook) },
                PopoverMenuItem(
                    title: String(localized: "Show in Finder"), systemImage: "folder", shortcut: "⌘F"
                ) { act(on: image, coordinator.showInFinder) }
            ])
    }

    private func mainItems(for image: ScreenshotImage) -> [PopoverMenuItem] {
        if coordinator.isPicking { return [.attachToChat { act(on: image, coordinator.attach) }] }
        let defaultAction = coordinator.defaultAction
        let items = [
            item(defaultAction, shortcut: "↵", image: image),
            item(defaultAction.alternate, shortcut: "⌘↵", image: image)
        ]
        return coordinator.offersAskAI
            ? items + [.askAI { act(on: image, coordinator.askAI) }] : items
    }

    private func item(
        _ action: ScreenshotDefaultAction, shortcut: String, image: ScreenshotImage
    ) -> PopoverMenuItem {
        let target = vm.pasteTarget
        let icon: PopoverMenuIcon =
            switch action {
            case .paste: .paste(target, fallback: "doc.on.clipboard")
            case .copy: .symbol("doc.on.doc")
            }
        return PopoverMenuItem(
            title: action.title(pastingInto: target), icon: icon, shortcut: shortcut
        ) { act(on: image) { coordinator.perform(action, on: $0) } }
    }

    func activate(at selection: Int) {
        if hasNoFolders { return coordinator.openSettings() }
        guard let image = image(at: selection) else { return }
        act(on: image) {
            if coordinator.isPicking { return coordinator.attach($0) }
            coordinator.perform(coordinator.defaultAction, on: $0)
        }
    }

    func secondary(at selection: Int) -> Bool {
        guard let image = image(at: selection) else { return false }
        if coordinator.isPicking { return true }
        act(on: image) { coordinator.perform(coordinator.defaultAction.alternate, on: $0) }
        return true
    }

    /// ⇥ would otherwise leave for the launcher and end the pick.
    func tab(at selection: Int, backwards: Bool) -> Bool { coordinator.isPicking }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        guard let image = image(at: selection) else { return false }
        switch shortcut {
        case .quickLook: act(on: image, coordinator.toggleQuickLook)
        case .showInFinder: act(on: image, coordinator.showInFinder)
        default: return false
        }
        return true
    }

    private func act(on image: ScreenshotImage, _ action: (ScreenshotImage) -> Void) {
        guard coordinator.isCurrent else { return }
        action(image)
    }

    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        let next = coordinator.selection(movedBy: delta, axis: axis, from: selection)
        // With one image ←→ go to the text, while ↑↓ never do.
        if next != nil || axis == .vertical { coordinator.notePicked() }
        return next
    }

    /// A click on an image, with either button.
    func select(_ index: Int) {
        vm.selection = index
        coordinator.notePicked()
    }

    /// Where the selection goes when `new` replaces `old`. The first image stays first, whichever it
    /// is, unless it is being previewed; any other keeps its image. Another search starts over, or
    /// where the screen was left.
    static func selection(
        _ selection: Int, from old: ScreenshotResults?, to new: ScreenshotResults, restored: Int?,
        isPreviewing: Bool = false
    ) -> Int {
        let last = max(new.images.count - 1, 0)
        guard let old, old.query == new.query else { return min(restored ?? 0, last) }
        guard selection > 0 || isPreviewing else { return 0 }
        if old.images.indices.contains(selection) {
            let id = old.images[selection].id
            if let index = new.images.firstIndex(where: { $0.id == id }) { return index }
        }
        return min(selection, last)
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(content(selection: selection, scroll: scroll))
    }

    @ViewBuilder
    private func content(selection: Int, scroll: ScrollIntent) -> some View {
        let sections = coordinator.sections.sections(of: library.results)
        if sections.isEmpty || hasNoFolders {
            ScreenshotsEmptyView(
                state: ScreenshotEmptyState(
                    results: library.results, folderCount: coordinator.folders.count))
        } else {
            ScreenshotGridView(
                sections: sections, pendingNote: pendingNote, selection: selection,
                thumbnails: coordinator.thumbnails, scroll: scroll,
                onSelect: select,
                onActivate: { activate(at: vm.selection) },
                onActions: {
                    select($0)
                    openActions()
                })
        }
    }

    /// Beside the results' title, as an image still to be read may belong among them.
    var pendingNote: String? {
        guard let results = library.results, !results.query.isEmpty else { return nil }
        return ScreenshotsEmptyView.pendingNote(results.pendingCount)
    }
}

extension ScreenshotDefaultAction {
    /// Names the app a paste goes to, once one is known.
    fileprivate func title(pastingInto target: PasteTarget?) -> String {
        switch self {
        case .paste: target?.pasteTitle ?? title
        case .copy: title
        }
    }
}

/// Keeps the search and the selection in step with the palette and the library.
struct ScreenshotsPaletteObserver: ViewModifier {
    let library: ScreenshotLibrary
    let coordinator: ScreenshotCoordinator
    /// Told whether the selection moved.
    let resultsChanged: (Bool) -> Void
    @Environment(PaletteState.self) private var palette

    /// Nil on every other screen, so that none of them redraws for this one.
    private var results: ScreenshotResults? { palette.mode == .screenshots ? library.results : nil }
    private var query: String? { palette.mode == .screenshots ? palette.query : nil }

    func body(content: Content) -> some View {
        content
            // Leaving clears the search, or its results would flash on the way back in.
            .onChange(of: query) { library.search(query ?? "") }
            .onChange(of: results) { old, new in
                guard let new else { return }
                let selection = ScreenshotsScreen.selection(
                    palette.selection, from: old, to: new, restored: palette.restoredSelection,
                    isPreviewing: coordinator.isPreviewing)
                let moved = selection != palette.selection
                palette.selection = selection
                resultsChanged(moved)
            }
            // After the results, which may move the selection to keep its image.
            .onChange(of: coordinator.selectedImage?.url) {
                guard coordinator.isPreviewing else { return }
                coordinator.followPreview()
                resultsChanged(true)
            }
            // Going back does not count as opening the screen, but does bump the token.
            .onChange(of: palette.followToken) {
                if palette.mode == .screenshots { coordinator.screenOpened() }
            }
    }
}

struct ScreenshotsEmptyView: View {
    let state: ScreenshotEmptyState

    var body: some View {
        switch state {
        case .loading:
            Color.clear
        case .noFolders:
            EmptyResults(
                text: String(localized: "No screenshot folders yet"),
                detail: String(localized: "Press ↵ to add one in Settings."),
                systemImage: "folder.badge.plus")
        case .unreadable:
            EmptyResults(
                text: String(localized: "Can’t read your screenshot folders"),
                detail: String(
                    localized: "Check that they exist and that Bellpull has permission to open them."),
                systemImage: "exclamationmark.triangle")
        case .noImages:
            EmptyResults(
                text: String(localized: "No images in your screenshot folders"),
                systemImage: SettingsTab.screenshots.systemImage)
        case .noMatches(let pendingCount):
            EmptyResults(
                text: String(localized: "No screenshots found"),
                detail: Self.pendingNote(pendingCount))
        }
    }

    static func pendingNote(_ count: Int) -> String? {
        count > 0 ? String(localized: "\(count) images not recognized yet") : nil
    }
}
