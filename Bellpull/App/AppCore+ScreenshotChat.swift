import AppKit

extension AppCore {
    func makeScreenshotChatCoordinator() -> ScreenshotChatCoordinator {
        ScreenshotChatCoordinator(
            chats: aiChats, access: .live, tool: .live,
            host: ScreenshotChatCoordinator.Host(
                isEnabled: { [settings] in settings.aiEnabled },
                mayReadImages: { [unowned self] in aiChatCoordinator.mayRead(.image, with: $0) },
                typedLine: { [palette] in palette.query(of: .ai) },
                closePalette: { [paletteCoordinator] in
                    if paletteCoordinator.isVisible { paletteCoordinator.hidePalette() }
                },
                show: { [paletteCoordinator] in paletteCoordinator.showPalette(mode: .ai, seeding: $0) },
                reopen: { [aiChats, settings, paletteCoordinator] chat in
                    guard settings.aiEnabled, aiChats.quickAI === chat, !paletteCoordinator.isVisible
                    else { return }
                    paletteCoordinator.showPalette(mode: .ai)
                },
                refuse: { [unowned self] in showMessage($0.message, tone: .neutral) },
                explainAccess: { [unowned self] in explainScreenCaptureAccess() }))
    }

    private func explainScreenCaptureAccess() {
        // An accessory app must activate first, or the dialog opens behind the frontmost app.
        if !paletteCoordinator.isVisible { NSApp.activate(ignoringOtherApps: true) }
        Task { @MainActor in
            let opensSettings = await reportFailure(
                title: String(localized: "Bellpull Can't Take Screenshots"),
                message: String(
                    localized: """
                        Allow Bellpull in System Settings › Privacy & Security › Screen & System Audio \
                        Recording, then try again. macOS may ask you to reopen Bellpull first.
                        """),
                symbol: CommandID.askAboutScreenshot.sfSymbol,
                recovery: String(localized: "Open System Settings…"))
            if opensSettings { ScreenCaptureAccess.live.openSettings() }
        }
    }
}
