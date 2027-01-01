import Foundation
import Observation

enum ChatBackgroundNotice {
    case completed, failed, needsPermission
}

/// Which live chat each surface shows; a chat is live in one place, and leaving never cancels it.
@MainActor
@Observable
final class AIChatSurfacesState {
    private(set) var quickAI: AIChatState
    private(set) var window: AIChatState
    /// Window conversations left mid-reply; each saves itself when its reply ends.
    private var answeringElsewhere: [UUID: AIChatState] = [:]

    @ObservationIgnored var windowIsOpen: @MainActor () -> Bool = { false }
    @ObservationIgnored var onBackgroundNotice: (@MainActor (ChatBackgroundNotice) -> Void)?

    private let history: ChatHistoryStore

    @ObservationIgnored var onReplyFinished: (@MainActor (AIChatState) -> Void)?

    /// Quick AI's text is the palette's, so whoever holds that clears what the edit left in it.
    @ObservationIgnored var onQuickAIEditEnded: (@MainActor () -> Void)?

    init(history: ChatHistoryStore) {
        self.history = history
        quickAI = AIChatState(history: history)
        window = AIChatState(history: history)
        for state in [quickAI, window] { follow(state) }
    }

    private func follow(_ state: AIChatState) {
        state.onReplyEnded = { [weak self] chat, result in
            self?.notifyIfBackground(result == .complete ? .completed : .failed, in: chat)
            if result == .complete { self?.onReplyFinished?(chat) }
        }
        state.onEditEnded = { [weak self] in
            guard let self, $0 === quickAI else { return }
            onQuickAIEditEnded?()
        }
    }

    func toolPermissionRequested(in id: UUID) {
        guard let chat = holder(of: id), chat.isStreaming else { return }
        notifyIfBackground(.needsPermission, in: chat)
    }

    private func notifyIfBackground(_ notice: ChatBackgroundNotice, in chat: AIChatState) {
        guard chat !== quickAI, chat !== window || !windowIsOpen() else { return }
        onBackgroundNotice?(notice)
    }

    private func makeState() -> AIChatState {
        let state = AIChatState(history: history)
        follow(state)
        return state
    }

    /// Conversations with a reply still arriving, wherever they are shown.
    var answeringIDs: Set<UUID> {
        Set(live.filter(\.isStreaming).map(\.session.id))
    }

    /// Whoever holds `id` right now, so a second surface never edits the same transcript.
    func holder(of id: UUID) -> AIChatState? {
        live.first { $0.holds(id) }
    }

    /// Whether either surface is on this very chat, not one that has taken its place.
    func shows(_ chat: AIChatState) -> Bool { chat === quickAI || chat === window }

    // MARK: - The window

    /// Reuses the live state wherever it is, so a reply still arriving keeps arriving on screen.
    @discardableResult
    func openInWindow(id: UUID) -> Bool {
        if window.holds(id) { return true }
        let next: AIChatState
        if quickAI.holds(id) {
            // Unlike ⌘J, nothing brings the query along, and an edit without its text is a trap.
            _ = quickAI.endEditing()
            next = quickAI
            quickAI = makeState()
        } else if let answering = answeringElsewhere.removeValue(forKey: id), answering.isStreaming {
            next = answering
        } else {
            let loaded = makeState()
            guard loaded.open(id: id) else { return false }
            next = loaded
        }
        show(next)
        return true
    }

    /// An empty chat is already new, so it only drops a preset picked in it; staged files stay.
    func newWindowChat() {
        guard window.session.messages.isEmpty else {
            show(makeState())
            return
        }
        if window.session.preset != nil { window.usePreset(nil) }
    }

    /// An empty chat takes the preset where it is, so its staged files and unsent line stay.
    func startWindowChat(from preset: ChatPreset) {
        newWindowChat()
        window.usePreset(preset)
    }

    func applyWindowOpenPolicy(opensTo: AIOpensTo, newAfter: AINewChatAfter, now: Date = Date()) {
        guard !window.isStreaming, window.edit == nil else { return }
        guard window.draft.isEmpty, window.pendingAttachments.isEmpty else { return }
        let hasTranscript = !window.session.messages.isEmpty
        guard hasTranscript || window.session.preset == nil else { return }
        let recent = history.conversations.first
        let decision = AIConversationOpenPolicy.decide(
            opensTo: opensTo, newAfter: newAfter,
            lastActiveAt: hasTranscript ? window.session.updatedAt : recent?.updatedAt, now: now)
        switch decision {
        case .resume:
            guard !hasTranscript, let recent, holder(of: recent.id) !== quickAI else { return }
            openInWindow(id: recent.id)
        case .startNew:
            newWindowChat()
        }
    }

    /// Quick AI's conversation moves over whole, reply and staged files included. With no message or
    /// file there, an empty window chat stays and takes the preset; false means the window kept its chat.
    @discardableResult
    func continueQuickAIInWindow(draft: String = "") -> Bool {
        let preset = quickAIPreset
        let hasContent =
            !quickAI.session.messages.isEmpty || !quickAI.pendingAttachments.isEmpty
            || quickAI.stagingReads > 0
        guard hasContent || (preset != nil && !window.session.messages.isEmpty) else {
            if let preset {
                window.usePreset(preset)
                dropUnusedQuickAIPreset()
            }
            // The chat stays, so the line joins the window chat's own unsent text rather than replace it.
            if !draft.isEmpty {
                window.draft = window.draft.isEmpty ? draft : window.draft + "\n" + draft
            }
            return false
        }
        let moved = quickAI
        quickAI = makeState()
        show(moved)
        if !draft.isEmpty { window.draft = draft }
        return true
    }

    /// As the chat has it now: its model and tools may have been changed since it took the preset.
    private var quickAIPreset: ChatPreset? {
        quickAI.session.preset.map {
            ChatPreset(
                id: $0.presetID, name: $0.name, iconSymbol: $0.symbol, instructions: $0.instructions,
                model: quickAI.session.model, toolScope: quickAI.toolScope)
        }
    }

    private func show(_ next: AIChatState) {
        if window.isStreaming { answeringElsewhere[window.session.id] = window }
        window = next
        answeringElsewhere = answeringElsewhere.filter { $0.value.isStreaming }
    }

    // MARK: - Quick AI

    /// Refused while another surface has it: two writers would each save over the other.
    @discardableResult
    func openInQuickAI(id: UUID) -> Bool {
        if quickAI.holds(id) {
            // The screen opens afresh, so the query that held the edit is gone.
            _ = quickAI.endEditing()
            return true
        }
        guard holder(of: id) == nil else { return false }
        return quickAI.open(id: id)
    }

    /// An empty chat takes the preset where it is, so its staged files stay; any other one ends.
    func startQuickAIChat(from preset: ChatPreset) {
        if !quickAI.session.messages.isEmpty { quickAI.startNewChat() }
        quickAI.usePreset(preset)
    }

    /// An empty chat is already new, so it only drops a preset called up in it; staged files stay.
    func newQuickAIChat() {
        guard quickAI.session.messages.isEmpty else { return quickAI.startNewChat() }
        dropUnusedQuickAIPreset()
    }

    /// The model `newQuickAIChat()` leaves the chat with; nil follows the default.
    var newQuickAIModel: AIModelSelection? {
        let session = quickAI.session
        return session.messages.isEmpty && session.preset == nil ? session.model : nil
    }

    /// What was brought from elsewhere waits in a chat with no messages; `keepsLine` is whether that is
    /// the chat Quick AI was already on, with a line typed into it.
    func attachInNewQuickAIChat(_ attachment: ChatAttachment) -> (
        keepsLine: Bool, refusal: ChatAttachmentRefusal?
    ) {
        let keepsLine = quickAI.session.messages.isEmpty
        newQuickAIChat()
        return (keepsLine, quickAI.attach(attachment))
    }

    /// A preset called up but never sent with goes; what was staged for it stays.
    func dropUnusedQuickAIPreset() {
        if quickAI.session.preset != nil { quickAI.usePreset(nil) }
    }

    // MARK: - Every surface

    func followPreset(id: UUID, to preset: ChatPreset?) {
        for state in live { state.followPreset(id: id, to: preset) }
    }

    func delete(id: UUID) {
        (holder(of: id) ?? window).delete(id: id)
        answeringElsewhere[id] = nil
    }

    /// Every doomed reply is cancelled before the clear: a cancel saves, which would bring it back.
    func deleteAll() {
        let doomed = live.filter { history.conversation(id: $0.session.id)?.isPinned != true }
        for state in doomed { state.cancel() }
        history.deleteAll()
        for state in doomed { state.startNewChat() }
        answeringElsewhere = answeringElsewhere.filter { entry in
            !doomed.contains { $0 === entry.value }
        }
    }

    /// Off, or quitting: every reply stops and saves, and both surfaces start over.
    func reset() {
        for state in live { state.startNewChat() }
        answeringElsewhere = [:]
    }

    /// A parked chat that has finished is already saved, so only one still answering counts.
    var live: [AIChatState] {
        [quickAI, window] + answeringElsewhere.values.filter(\.isStreaming)
    }
}
