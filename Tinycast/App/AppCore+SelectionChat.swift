import AppKit

extension AppCore {
    func makeSelectionChatCoordinator() -> SelectionChatCoordinator {
        SelectionChatCoordinator(
            chats: aiChats, isEnabled: { [settings] in settings.aiEnabled },
            startReading: { [unowned self] in startReadingSelection() },
            typedLine: { [palette] in palette.query(of: .ai) },
            show: { [paletteCoordinator] in paletteCoordinator.showPalette(mode: .ai, seeding: $0) },
            refuse: { [unowned self] in showMessage($0, tone: .danger) },
            needsAccessibility: { [unowned self] message in
                NSApp.activate(ignoringOtherApps: true)
                Task { @MainActor in
                    let opensSettings = await reportFailure(
                        title: String(localized: "Bellpull Can't Read Your Selection"), message: message,
                        symbol: CommandID.askAboutSelection.sfSymbol,
                        recovery: String(localized: "Open System Settings"))
                    if opensSettings { Permissions.openAccessibilitySettings() }
                }
            })
    }

    /// The target is found first, since hiding the palette forgets what it covered.
    private func startReadingSelection() -> SelectionChatCoordinator.Reading {
        let limit = AIAttachmentBudget.maxSelectedTextBytes
        let app = paletteCoordinator.targetApp
        let isVisible = paletteCoordinator.isVisible
        let source =
            isVisible
            ? InjectionTarget.behindPalette(ownWindow: paletteCoordinator.previousOwnWindow, app: app)
            : InjectionTarget.current()
        let ownText = source?.ownEditor?.injectableSelection
        if isVisible { paletteCoordinator.hidePalette(restoreFocus: ownText != nil) }
        if let ownText { return { try QuickActionRunner.accepted(ownText, maxBytes: limit) } }
        return { [textInjector] in
            try await QuickActionRunner.selection(in: app, using: textInjector, maxBytes: limit)
        }
    }
}
