import AppKit

/// Close Window and Toggle Fullscreen, from their Actions rows to what the window did about it.
@MainActor
final class WindowSwitchActions {
    struct Timing {
        var interval = Duration.milliseconds(100)
        var closeTimeout = Duration.seconds(3)
        var fullScreenTimeout = Duration.seconds(2)
    }

    private let session: WindowSwitchSession
    private let palette: PaletteState
    private let controls: WindowSwitchControls
    private let timing: Timing
    /// Nil, once reported, when the row's app is gone or can't be controlled.
    private let resolve: (WindowSwitchEntry) -> WindowSwitchSweep.Element?
    private let switchTo: (WindowSwitchEntry) -> Void
    private let showFailure: (String) -> Void

    init(
        session: WindowSwitchSession, palette: PaletteState,
        controls: WindowSwitchControls = .live, timing: Timing = Timing(),
        resolve: @escaping (WindowSwitchEntry) -> WindowSwitchSweep.Element?,
        switchTo: @escaping (WindowSwitchEntry) -> Void, showFailure: @escaping (String) -> Void
    ) {
        self.session = session
        self.palette = palette
        self.controls = controls
        self.timing = timing
        self.resolve = resolve
        self.switchTo = switchTo
        self.showFailure = showFailure
        session.onRowsRemoved = { [weak session, weak palette] removed in
            guard let session, let palette, palette.mode == .switchWindows else { return }
            // The index may outlive a longer list, so read the row the list actually highlighted.
            let selected = palette.clampedSelection(rowCount: session.filtered.count + removed.count)
            palette.selection = selected - removed.count { $0 < selected }
            palette.selection = palette.clampedSelection(rowCount: session.filtered.count)
            if removed.contains(selected) { session.selectionLost() }
        }
    }

    func menuItems(for entry: WindowSwitchEntry) -> [PopoverMenuItem] {
        guard !entry.isWindowless else { return [] }
        var items: [PopoverMenuItem] = []
        if entry.isOnDesktop {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Toggle Fullscreen"),
                    systemImage: "arrow.up.left.and.arrow.down.right", shortcut: "⌃⇧F"
                ) { [self] in toggleFullScreen(entry) })
        }
        items.append(
            PopoverMenuItem(
                title: String(localized: "Close Window"), systemImage: "xmark.rectangle", shortcut: "⌃⇧W"
            ) { [self] in close(entry) })
        return items
    }

    /// The row leaves once the window does, as an app may ask before it lets the window go.
    func close(_ entry: WindowSwitchEntry) {
        guard !entry.isWindowless, !session.isFollowing(entry.handle),
            let listed = session.element(for: entry.handle)
        else { return }
        // Before `resolve`, which would report an app that quit with the window.
        guard controls.closeProgress(listed) != .closed else { return session.remove([entry.handle]) }
        guard let element = resolve(entry) else { return }
        guard controls.pressClose(element) else {
            return showFailure(String(localized: "Couldn’t close “\(entry.displayTitle)”"))
        }
        session.follow(entry.handle) { [self] in
            let progress = await settled(within: timing.closeTimeout) { [controls] in
                let progress = controls.closeProgress(element)
                return progress == .open ? nil : progress
            }
            guard !Task.isCancelled else { return }
            switch progress {
            case .closed: session.remove([entry.handle])
            case .asking: switchTo(entry)
            case .open, nil: showFailure(String(localized: "“\(entry.displayTitle)” is still open"))
            }
        }
    }

    /// Only a window on the desktop has a screen to fill, so the other rows offer nothing to toggle.
    func toggleFullScreen(_ entry: WindowSwitchEntry) {
        guard entry.isOnDesktop, !session.isFollowing(entry.handle), let element = resolve(entry)
        else { return }
        guard let isFullScreen = controls.isFullScreen(element),
            controls.requestFullScreen(element, !isFullScreen)
        else { return reportFullScreen(entry) }
        // An accepted request may still do nothing, and a failed one may still take effect.
        session.follow(entry.handle) { [self] in
            let changed: Bool? = await settled(within: timing.fullScreenTimeout) { [controls] in
                controls.isFullScreen(element) == !isFullScreen ? true : nil
            }
            guard !Task.isCancelled else { return }
            if changed == true { switchTo(entry) } else { reportFullScreen(entry) }
        }
    }

    private func reportFullScreen(_ entry: WindowSwitchEntry) {
        showFailure(String(localized: "Couldn’t toggle fullscreen for “\(entry.displayTitle)”"))
    }

    /// Nil on timeout, or once the list that asked is gone.
    private func settled<Answer>(
        within timeout: Duration, _ answer: () -> Answer?
    ) async -> Answer? {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            try? await Task.sleep(for: timing.interval)
            if Task.isCancelled { return nil }
            if let answer = answer() { return answer }
        }
        return nil
    }
}
