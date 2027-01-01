import AppKit

extension AppCore {
    func makeChatContentCoordinator() -> ChatContentCoordinator {
        let reader = ChatContentReader { [notesStore] in await notesStore.contents(of: $0) }
        return ChatContentCoordinator(
            chats: aiChats, read: { await reader.read($0) },
            host: ChatContentCoordinator.Host(
                isEnabled: { [settings] in settings.aiEnabled },
                mayRead: { [unowned self] in aiChatCoordinator.mayRead($0, with: $1) },
                screenVisit: { [palette, paletteCoordinator] in
                    paletteCoordinator.isVisible ? palette.screenVisit : nil
                },
                currentPick: { [palette] in palette.chatPick },
                typedLine: { [palette] in palette.query(of: .ai) },
                show: { [unowned self] in
                    notesCoordinator.closeSwitcher(focusEditor: false)
                    paletteCoordinator.closePreview()
                    paletteCoordinator.showPalette(mode: .ai, seeding: $0)
                },
                openPicker: { [palette, paletteCoordinator] source in
                    paletteCoordinator.showPalette(mode: source.picker, seeding: "")
                    return palette.beginChatPick()
                },
                closePicker: { [palette, paletteCoordinator] toQuickAI in
                    guard toQuickAI else { return paletteCoordinator.hidePalette() }
                    paletteCoordinator.closePreview()
                    palette.endChatPick()
                },
                refuse: { [unowned self] in showMessage($0.message, tone: .neutral) }))
    }
}
