import Foundation

/// The palette's AI screen: summoning, the open policy, and handing a chat on to the window.
@MainActor
final class QuickAICoordinator {
    private let chats: AIChatSurfacesState
    private let settings: AppSettings
    private let palette: PaletteState
    private let paletteCoordinator: PaletteCoordinator
    private unowned let core: AppCore

    init(
        chats: AIChatSurfacesState, settings: AppSettings, palette: PaletteState,
        paletteCoordinator: PaletteCoordinator, core: AppCore
    ) {
        self.chats = chats
        self.settings = settings
        self.palette = palette
        self.paletteCoordinator = paletteCoordinator
        self.core = core
        chats.onQuickAIEditEnded = { [palette] in palette.clearQuery(of: .ai) }
    }

    private var chat: AIChatState { chats.quickAI }
    private var chatCoordinator: AIChatCoordinator { core.aiChatCoordinator }
    var aiSettings: AISettingsStore { core.aiSettings }

    func show() {
        guard settings.aiEnabled else { return }
        // Not `togglePalette`: the open policy decides a chat only on the way in.
        guard !paletteCoordinator.isShowing(.ai) else {
            paletteCoordinator.hidePalette()
            return
        }
        applyOpenPolicy()
        paletteCoordinator.showPalette(mode: .ai)
    }

    /// A link's text, typed but never sent: whether to ask is still the reader's call.
    func show(draft: String) {
        guard settings.aiEnabled else { return }
        applyOpenPolicy()
        paletteCoordinator.showPalette(mode: .ai, seeding: draft)
    }

    /// ⇥ and the AI fallback: a fresh chat that carries the question, already asked.
    func ask(_ prompt: String) {
        guard settings.aiEnabled else { return }
        // No question is no reason to skip the open policy: this is a summon, not an ask.
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            show()
            return
        }
        chat.startNewChat()
        paletteCoordinator.showPalette(mode: .ai)
        send(prompt)
    }

    /// An exchange from outside chat, shown with an empty field: the follow-up is the reader's to type.
    func show(question: String, answer: String) {
        guard settings.aiEnabled else { return }
        chat.startNewChat(question: question, answer: answer)
        paletteCoordinator.showPalette(mode: .ai, seeding: "")
    }

    /// Off leaves the screen too, so the palette never shows a feature that is gone.
    func leave() {
        let showsChat = palette.mode == .ai || palette.mode == .aiHistory || palette.chatPick != nil
        if showsChat { palette.prepare(mode: .launcher) }
    }

    /// A file pasted at the launcher belongs in Quick AI, never in a search for its name.
    func attachPastedFileFromLauncher(files: [URL]) -> Bool {
        guard settings.aiEnabled, !files.isEmpty else { return false }
        show()
        return attachPastedFile(files: files)
    }

    func attachPastedFile(files: [URL]) -> Bool {
        chatCoordinator.attachPastedFile(files: files, to: chat)
    }

    /// A file panel leaves the palette up behind it, so the typed line is there afterwards.
    func chooseFiles() {
        chatCoordinator.chooseFiles(for: chat)
    }

    /// macOS's question closes the palette, which keeps its screen until the answer brings it back.
    func attachSafariPage() {
        let chat = chat
        Task {
            await chatCoordinator.attachSafariPage(to: chat) { [chats, settings, paletteCoordinator] in
                guard settings.aiEnabled, chats.quickAI === chat, !paletteCoordinator.isVisible else { return }
                paletteCoordinator.showPalette(mode: .ai)
            }
        }
    }

    func attachScreenshot() {
        chatCoordinator.attachScreenshot(to: chat)
    }

    var contentSources: [ChatContentSource] { chatCoordinator.contentSources }

    func attachContent(from source: ChatContentSource) {
        chatCoordinator.attachContent(from: source, to: chat)
    }

    /// The one place deciding whether summoning resumes; Pop to Root only forgets the screen.
    private func applyOpenPolicy() {
        chats.dropUnusedQuickAIPreset()
        // Even when Pop to Root would still bring the screen back: a summon starts from the chat as sent.
        _ = chat.endEditing()
        // A reply still arriving was asked for; resetting would discard the answer.
        guard !chat.isStreaming else { return }
        let recent = core.chatHistory.conversations.first
        let hasTranscript = !chat.session.messages.isEmpty
        // Staged files are unsent work: neither branch may throw them away on a plain re-summon.
        let hasStaging = !chat.pendingAttachments.isEmpty || chat.stagingReads > 0
        // From history when nothing is resident, so the verdict still holds after a relaunch.
        let lastActiveAt = hasTranscript ? chat.session.updatedAt : recent?.updatedAt
        let decision = AIConversationOpenPolicy.decide(
            opensTo: core.aiSettings.opensTo, newAfter: core.aiSettings.newChatAfter,
            lastActiveAt: lastActiveAt, now: Date())
        switch decision {
        case .resume:
            guard !hasTranscript, !hasStaging, let recent else { return }
            // The window may have it open, in which case this summon starts fresh instead.
            chats.openInQuickAI(id: recent.id)
        case .startNew:
            // An empty chat is already new; resetting it would only drop what is staged in it.
            guard hasTranscript else { return }
            chat.startNewChat()
        }
    }

    @discardableResult
    func send(_ input: String) -> Bool {
        let sent = chatCoordinator.send(input, in: chat)
        showNotice()
        return sent
    }

    /// Only an empty chat shows its notice on the screen; over a transcript a refusal would be silent.
    private func showNotice() {
        guard !chat.session.messages.isEmpty, let notice = chat.notice else { return }
        core.showMessage(notice, tone: .danger)
    }

    func startNewChat() {
        chat.startNewChat()
        // A fresh conversation, not a fresh root: whatever opened chat is still behind it.
        palette.replace(mode: .ai)
    }

    func showHistory() {
        palette.push(mode: .aiHistory)
    }

    /// A chat the window holds opens there, since two writers would each save over the other.
    func openChat(id: UUID) {
        guard chats.openInQuickAI(id: id) else {
            continueInChat(id: id)
            return
        }
        // History is left behind rather than stacked under, so one back step leaves chat for good.
        _ = palette.pop()
        palette.replace(mode: .ai)
    }

    /// Chat History's ⌘J: a saved chat opens in the window, taken over from Quick AI if it is there.
    func continueInChat(id: UUID) {
        paletteCoordinator.hidePalette(restoreFocus: false)
        chatCoordinator.openChat(id: id)
        chatCoordinator.showWindow()
    }

    func deleteChat(id: UUID) {
        chats.delete(id: id)
    }

    func deleteAllChats() async {
        await chatCoordinator.deleteAllChats()
    }

    /// The window takes the conversation over; the palette closes behind it, as Settings' does.
    func continueInChat() {
        let draft = palette.query
        palette.query = ""
        paletteCoordinator.hidePalette(restoreFocus: false)
        chatCoordinator.continueInWindow(draft: draft)
    }

    func stopResponse() {
        chatCoordinator.stopResponse(in: chat)
    }

    func regenerate() {
        chatCoordinator.regenerate(in: chat)
        showNotice()
    }

    @discardableResult
    func editMessage(_ id: UUID? = nil) -> Bool {
        guard
            let text = chatCoordinator.beginEditing(id, in: chat, settingAside: palette.query)
        else { return false }
        palette.rewriteQuery(text)
        return true
    }

    @discardableResult
    func cancelEditing() -> Bool {
        guard let draft = chat.endEditing() else { return false }
        palette.rewriteQuery(draft)
        return true
    }

    func copyLastResponse() {
        chatCoordinator.copyLastResponse(in: chat)
    }

    /// What ↵ does over a finished reply.
    var defaultAction: QuickAIDefaultAction { settings.quickAIDefaultAction }

    func perform(_ action: QuickAIDefaultAction) {
        switch action {
        case .paste: pasteLastResponse()
        case .copy: copyLastResponseAndClose()
        case .continueInChat: continueInChat()
        }
    }

    /// The text a paste would have delivered, unmarked so clipboard history keeps it like any copy.
    private func copyLastResponseAndClose() {
        guard let text = chat.pastableResponse else { return }
        paletteCoordinator.hidePalette()
        guard Paster.copyPlainText(text) else { return }
        core.showMessage(String(localized: "Copied"))
    }

    @discardableResult
    func pasteLastResponse() -> Bool {
        guard let text = chat.pastableResponse else { return false }
        Paster.pasteString(
            text, into: paletteCoordinator.dismissForPaste(),
            completion: core.clipboardCoordinator.reportFailedPaste)
        return true
    }

    /// Backspace on an empty composer takes the last staged image before it backs out of chat.
    func removeLastAttachment() -> Bool {
        chat.removeLastAttachment()
    }

    func clearAttachments() {
        chat.clearAttachments()
    }
}
