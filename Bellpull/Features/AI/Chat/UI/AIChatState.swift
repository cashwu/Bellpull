import Foundation
import Observation

@MainActor
@Observable
final class AIChatState {
    private(set) var session = ChatSession()
    private(set) var isStreaming = false
    private(set) var isThinking = false
    private(set) var notice: String?
    /// Files staged for the next message; they go out with whatever is typed next.
    private(set) var pendingAttachments: [ChatAttachment] = []
    /// The window's unsent text; Quick AI's lives in the palette query instead.
    var draft = ""
    /// The question being edited; sending then replaces it and everything after it.
    private(set) var edit: ChatEdit? {
        didSet { if oldValue != nil, edit == nil { onEditEnded?(self) } }
    }
    /// This chat's tools menu; a new chat starts with every connected server on.
    var toolScope = ChatToolScope()

    /// Pasted or dropped files, web pages and screenshots still on their way, which are not in `pendingAttachments` yet.
    var stagingReads = 0

    /// Every path that consumes or drops the staged images moves this on, so a late decode knows
    @ObservationIgnored private(set) var stagingGeneration = 0

    private let history: ChatHistoryStore
    @ObservationIgnored private var replyTask: Task<Void, Never>?
    @ObservationIgnored private var replyGeneration = 0
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    /// Deltas buffered between flushes, so the transcript re-renders per cadence, not per token.
    @ObservationIgnored private var pendingText = ""
    @ObservationIgnored private var pendingReasoning = ""
    /// When the reply's latest stretch of thinking began, so its fold can say for how long.
    @ObservationIgnored private var reasoningStartedAt: Date?
    /// Cancellation is saved as a failure but is not a provider result.
    @ObservationIgnored var onReplyEnded: (@MainActor (AIChatState, ChatMessage.State) -> Void)?
    /// Told however an edit ends, so text kept outside the chat goes with it.
    @ObservationIgnored var onEditEnded: (@MainActor (AIChatState) -> Void)?
    @ObservationIgnored private var flushTask: Task<Void, Never>?
    @ObservationIgnored private var lastFlush = ContinuousClock().now

    private static let flushInterval: Duration = .milliseconds(40)

    init(history: ChatHistoryStore) {
        self.history = history
    }

    @discardableResult
    func send(
        _ input: String, using provider: any AIProvider, model: AIModelSelection? = nil,
        webSearch: Bool = false, instructions: String? = nil,
        contextBudget: Int = ChatSession.defaultTextBudget,
        attachmentLimits: EarlierAttachments.Limits = .everything, toolScope: String? = nil
    ) -> Bool {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // A provider was built for this, so whatever refused before no longer does.
        notice = nil
        guard !text.isEmpty || !pendingAttachments.isEmpty, !isStreaming else { return false }
        if isEditingFirstMessage { history.setGeneratedTitle(nil, id: session.id) }
        session = nextSession
        session.append(
            ChatMessage(
                role: .user, text: text, images: pendingAttachments.compactMap(\.image),
                documents: pendingAttachments.compactMap(\.document), toolScope: toolScope))
        clearStaging()
        pendingAttachments = edit?.attachments ?? []
        edit = nil
        if let model { session.model = model }
        startReply(
            using: provider, webSearch: webSearch, instructions: instructions,
            contextBudget: contextBudget, attachmentLimits: attachmentLimits)
        return true
    }

    /// The chat's own route from now on; a saved chat records it at once, a new one on first send.
    func setModel(_ model: AIModelSelection) {
        session.model = model
        history.setModel(model, id: session.id)
    }

    /// Only an empty chat takes one; nil hands the chat back to the default model and every tool.
    @discardableResult
    func usePreset(_ preset: ChatPreset?) -> Bool {
        guard session.messages.isEmpty, !isStreaming else { return false }
        session.preset = preset?.stamp
        session.model = preset?.model
        toolScope = preset?.toolScope ?? ChatToolScope()
        // It was about the setup this replaces.
        notice = nil
        return true
    }

    /// An empty chat follows its preset's edits and deletion; a started one keeps its stamp.
    func followPreset(id: UUID, to preset: ChatPreset?) {
        guard session.preset?.presetID == id else { return }
        usePreset(preset)
    }

    /// Asks again for the last reply; the question goes out with the files the model takes.
    @discardableResult
    func regenerate(
        using provider: any AIProvider, model: AIModelSelection? = nil, webSearch: Bool = false,
        instructions: String? = nil, contextBudget: Int = ChatSession.defaultTextBudget,
        attachmentLimits: EarlierAttachments.Limits = .everything
    ) -> Bool {
        guard canRegenerate, session.dropTrailingReply() else { return false }
        notice = nil
        if let model { session.model = model }
        startReply(
            using: provider, webSearch: webSearch, instructions: instructions,
            contextBudget: contextBudget, attachmentLimits: attachmentLimits)
        return true
    }

    var canRegenerate: Bool {
        !isStreaming && edit == nil && session.messages.last?.role == .assistant
    }

    // MARK: - Editing a question

    var canEditMessages: Bool { !isStreaming && session.lastQuestion != nil }

    /// ⌘E and ↑ start an edit but never move one already open to another question.
    var canEditLastQuestion: Bool { canEditMessages && edit == nil }

    var isEditingFirstMessage: Bool {
        edit != nil && edit?.messageID == session.messages.first?.id
    }

    /// What the next message goes out after: an edit replaces its question and all that followed.
    var nextSession: ChatSession {
        guard let edit else { return session }
        var kept = session
        kept.dropMessages(from: edit.messageID)
        return kept
    }

    /// Stages the question's files; its text is the caller's to show, since Quick AI's is the query.
    func beginEditing(_ id: UUID, settingAside draft: String) -> ChatMessage? {
        guard canEditMessages, edit?.messageID != id,
            let question = session.messages.first(where: { $0.id == id && $0.role == .user })
        else { return nil }
        edit = ChatEdit(
            messageID: id, draft: edit?.draft ?? draft,
            attachments: edit?.attachments ?? pendingAttachments)
        clearStaging()
        pendingAttachments = question.attachments
        scalePreviews()
        return question
    }

    /// Off the main actor: a sent picture is up to 1,568 px, and a question carries six.
    private func scalePreviews() {
        let pictures = pendingAttachments.compactMap { file in file.image.map { (file.id, $0.data) } }
        guard !pictures.isEmpty else { return }
        previewTask = Task { [weak self] in
            for (id, picture) in pictures {
                let preview = await Task.detached(priority: .userInitiated) {
                    ChatAttachmentReader.preview(picture)
                }.value
                guard let self, !Task.isCancelled else { return }
                // Removed meanwhile; the pictures after it still need theirs.
                guard let index = pendingAttachments.firstIndex(where: { $0.id == id }) else { continue }
                pendingAttachments[index].preview = preview
            }
        }
    }

    /// Hands back the text set aside when the edit began; nil when nothing was being edited.
    func endEditing() -> String? {
        guard let ended = edit else { return nil }
        edit = nil
        clearStaging()
        pendingAttachments = ended.attachments
        return ended.draft
    }

    /// The question is out of reach with its chat, so the text over it is nobody's draft.
    private func dropEdit() {
        guard edit != nil else { return }
        edit = nil
        draft = ""
    }

    private func startReply(
        using provider: any AIProvider, webSearch: Bool, instructions: String?, contextBudget: Int,
        attachmentLimits: EarlierAttachments.Limits
    ) {
        let request = AIRequest(
            instructions: instructions,
            messages: session.requestMessages(
                textBudget: contextBudget, attachments: attachmentLimits),
            webSearch: webSearch, conversationID: session.id)
        session.append(ChatMessage(role: .assistant, text: "", state: .streaming))
        session.preset?.toolScope = toolScope
        isStreaming = true
        isThinking = false
        reasoningStartedAt = nil
        history.save(session)

        replyGeneration += 1
        let generation = replyGeneration
        replyTask = Task { [weak self, provider] in
            do {
                for try await event in provider.stream(request) {
                    guard let self, !Task.isCancelled, self.replyGeneration == generation else {
                        return
                    }
                    self.receive(event)
                }
                guard let self, !Task.isCancelled, self.replyGeneration == generation,
                    self.isStreaming
                else { return }
                self.finishLast(
                    state: .failed, fallback: String(localized: "The response ended unexpectedly."))
            } catch {
                guard let self, !Task.isCancelled, self.replyGeneration == generation,
                    self.isStreaming
                else { return }
                self.finishLast(state: .failed, fallback: error.localizedDescription)
            }
        }
    }

    func report(_ message: String) {
        notice = message
    }

    /// Refused, not truncated: the composer is the last place an oversized turn can be explained.
    @discardableResult
    func attach(_ attachment: ChatAttachment) -> ChatAttachmentRefusal? {
        // Deliberately not de-duped: pasting the same file twice means you wanted it twice.
        guard pendingAttachments.count < AIAttachmentBudget.maxCount else { return .count }
        guard
            AIAttachmentBudget.admits(
                images: pendingAttachments.compactMap(\.image),
                documents: pendingAttachments.compactMap(\.document),
                addingBytes: attachment.payload.byteCount)
        else { return .size }
        pendingAttachments.append(attachment)
        return nil
    }

    func removeAttachment(_ id: UUID) {
        pendingAttachments.removeAll { $0.id == id }
    }

    @discardableResult
    func removeLastAttachment() -> Bool {
        guard !pendingAttachments.isEmpty else { return false }
        pendingAttachments.removeLast()
        return true
    }

    func clearAttachments() {
        clearStaging()
    }

    private func clearStaging() {
        previewTask?.cancel()
        previewTask = nil
        pendingAttachments = []
        stagingGeneration += 1
    }

    func cancel() {
        replyGeneration += 1
        replyTask?.cancel()
        replyTask = nil
        guard isStreaming else {
            discardPendingText()
            return
        }
        finishLast(state: .failed, fallback: String(localized: "Cancelled"), cancelled: true)
    }

    func startNewChat() {
        cancel()
        clearSession()
    }

    /// An exchange from outside chat, ready to be asked about; nothing is saved until something is.
    func startNewChat(question: String, answer: String) {
        startNewChat()
        session.append(ChatMessage(role: .user, text: question))
        session.append(ChatMessage(role: .assistant, text: answer))
    }

    /// A preset's tools belong to its chat, so the plain chat after it starts with every server on.
    private func clearSession() {
        if session.preset != nil { toolScope = ChatToolScope() }
        session = ChatSession()
        dropEdit()
        notice = nil
        clearStaging()
    }

    /// Staged images belong to the conversation they were picked in; leaving it drops them.
    @discardableResult
    func open(id: UUID) -> Bool {
        if session.id == id, !session.messages.isEmpty { return true }
        guard let loaded = history.session(id: id) else { return false }
        let leavesPreset = session.preset != nil
        cancel()
        session = loaded
        dropEdit()
        if let preset = loaded.preset {
            toolScope = preset.toolScope
        } else if leavesPreset {
            toolScope = ChatToolScope()
        }
        notice = nil
        clearStaging()
        return true
    }

    func delete(id: UUID) {
        if session.id == id {
            cancel()
            clearSession()
        }
        history.delete(id: id)
    }

    /// The latest reply's report, so a reopened chat still knows what its last turn cost.
    var usage: AIUsage? {
        session.messages.last { $0.role == .assistant && $0.usage != nil }?.usage
    }

    func holds(_ id: UUID) -> Bool {
        session.id == id && !session.messages.isEmpty
    }

    var liveStatus: String? { isThinking ? String(localized: "Thinking…") : nil }

    var lastAssistantText: String? {
        session.messages.last(where: { $0.role == .assistant && !$0.text.isEmpty })?.text
    }

    /// What `finishLast` saves for a reply with no text, in each language it may have been saved in.
    private static let emptyReplies = Set(
        Bundle.bellpull.localizations.compactMap { language in
            Bundle.bellpull.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))?
                .localizedString(forKey: "No response", value: nil, table: nil)
        })

    /// The reply another app can take: the last one, whole, without its suggested replies.
    var pastableResponse: String? {
        guard let last = session.messages.last, last.role == .assistant, last.state == .complete,
            !Self.emptyReplies.contains(last.text)
        else { return nil }
        // Per segment, as the transcript hides them: after a search the fence starts no line.
        var answer = last.segments.reduce(into: "") { answer, segment in
            guard case .text(let text) = segment else { return }
            let prose = ChatChoices.split(text).text
            // `split` trims what it leaves, which may be the break after the segment before.
            answer += prose == text ? text : text.prefix(while: \.isWhitespace) + prose
        }
        if answer != last.text { answer = answer.trimmingCharacters(in: .whitespacesAndNewlines) }
        return answer.allSatisfy(\.isWhitespace) ? nil : answer
    }

    enum ReturnAction: Equatable {
        case stop, send
        case perform(QuickAIDefaultAction)

        /// The keycap beside an action in the ⌘K menu: ↵ while that is what ↵ runs.
        func keycap(of action: QuickAIDefaultAction) -> String {
            if self == .perform(action), action != .paste { return "↵" }
            return switch action {
            case .paste: "⌘↵"
            case .copy: "⇧⌘C"
            case .continueInChat: "⌘J"
            }
        }
    }

    /// What ↵ does in Quick AI, where `input` is the palette's query.
    func returnAction(for input: String, defaultAction: QuickAIDefaultAction) -> ReturnAction {
        if isStreaming { return .stop }
        guard input.allSatisfy(\.isWhitespace), pendingAttachments.isEmpty, stagingReads == 0,
            edit == nil, pastableResponse != nil
        else { return .send }
        return .perform(defaultAction)
    }

    private func receive(_ event: AIStreamEvent) {
        switch event {
        case .text(let text):
            guard let last = session.messages.last, last.role == .assistant else { return }
            if isThinking { isThinking = false }
            // Buffered in order: thinking before this text must land before it, not after.
            if !pendingReasoning.isEmpty { flushPendingText() }
            queueDelta(text)
        case .thinking:
            isThinking = true
        case .reasoning(let text):
            guard let last = session.messages.last, last.role == .assistant else { return }
            isThinking = true
            if !pendingText.isEmpty { flushPendingText() }
            pendingReasoning += text
            scheduleFlush()
        case .searching(let query):
            flushPendingText()
            guard var message = session.messages.last, message.role == .assistant else { return }
            isThinking = false
            message.searches.append(
                ChatSearch(
                    query: query, isComplete: false, textOffset: message.text.count,
                    sequence: message.nextSequence))
            session.replaceLast(with: message)
        case .searched(let query):
            flushPendingText()
            guard var message = session.messages.last, message.role == .assistant else { return }
            if let index = message.searches.lastIndex(where: { !$0.isComplete }) {
                message.searches[index].query = message.searches[index].query ?? query
            }
            message.searches = message.searches.map { Self.completed($0) }
            session.replaceLast(with: message)
        case .toolCall(let id, let origin, let title):
            flushPendingText()
            guard var message = session.messages.last, message.role == .assistant else { return }
            isThinking = false
            message.toolUses.append(
                ChatToolUse(
                    callID: id, origin: origin, title: title, state: .running,
                    textOffset: message.text.count, sequence: message.nextSequence))
            session.replaceLast(with: message)
        case .toolResult(let id, let isError):
            guard var message = session.messages.last, message.role == .assistant else { return }
            guard let index = message.toolUses.lastIndex(where: { $0.callID == id }) else { return }
            message.toolUses[index].state = isError ? .failed : .completed
            session.replaceLast(with: message)
        case .toolCallRequested, .responseOutput:
            break
        case .usage(let usage):
            guard var message = session.messages.last, message.role == .assistant else { return }
            message.usage = usage
            session.replaceLast(with: message)
        case .finished:
            finishLast(state: .complete, fallback: String(localized: "No response"))
        }
    }

    /// A due leading flush keeps the first token instant; the trailing task coalesces the rest.
    private func queueDelta(_ text: String) {
        pendingText += text
        scheduleFlush()
    }

    private func scheduleFlush() {
        guard flushTask == nil else { return }
        if ContinuousClock().now - lastFlush >= Self.flushInterval { flushPendingText() }
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: Self.flushInterval)
            guard let self, !Task.isCancelled else { return }
            self.flushTask = nil
            self.flushPendingText()
        }
    }

    private func flushPendingText() {
        guard !pendingText.isEmpty || !pendingReasoning.isEmpty else { return }
        guard var message = session.messages.last, message.role == .assistant else {
            pendingText = ""
            pendingReasoning = ""
            return
        }
        appendReasoning(pendingReasoning, to: &message)
        pendingReasoning = ""
        if !pendingText.isEmpty {
            // Text after a search means the search is over, whether or not the route says so.
            message.searches = message.searches.map { Self.completed($0) }
            // The answer resuming is where that stretch of thinking ended.
            closeReasoning(in: &message)
        }
        message.text += pendingText
        pendingText = ""
        session.replaceLast(with: message)
        lastFlush = ContinuousClock().now
    }

    private func discardPendingText() {
        flushTask?.cancel()
        flushTask = nil
        pendingText = ""
        pendingReasoning = ""
    }

    private func finishLast(state: ChatMessage.State, fallback: String, cancelled: Bool = false) {
        guard isStreaming else { return }
        flushPendingText()
        discardPendingText()
        guard var message = session.messages.last, message.role == .assistant else { return }
        if state == .failed, !message.text.isEmpty {
            message.text += "\n\n\(fallback)"
        } else if message.text.isEmpty {
            message.text = fallback
        }
        message.state = state
        closeReasoning(in: &message)
        message.searches = message.searches.map { Self.completed($0) }
        // A call still running when the turn ends never reported back, whatever ended the turn.
        message.toolUses = message.toolUses.map { Self.settled($0) }
        session.replaceLast(with: message)
        history.save(session)
        isStreaming = false
        isThinking = false
        replyTask = nil
        if !cancelled { onReplyEnded?(self, state) }
    }

    /// Thinking after answer text is a new stretch, pinned where the answer paused for it.
    private func appendReasoning(_ text: String, to message: inout ChatMessage) {
        guard !text.isEmpty else { return }
        let offset = message.text.count
        if let last = message.reasoning.last, last.textOffset == offset, last.duration == nil {
            message.reasoning[message.reasoning.count - 1].text += text
            return
        }
        // A route's block separator opening a stretch is not text the fold should start with.
        let opening = String(text.drop(while: \.isWhitespace))
        guard !opening.isEmpty else { return }
        reasoningStartedAt = Date()
        message.reasoning.append(ChatReasoning(text: opening, textOffset: offset, duration: nil))
    }

    private func closeReasoning(in message: inout ChatMessage) {
        guard let last = message.reasoning.last, last.duration == nil,
            let started = reasoningStartedAt
        else { return }
        message.reasoning[message.reasoning.count - 1].duration = Date().timeIntervalSince(started)
        reasoningStartedAt = nil
    }
}

extension AIChatState {
    fileprivate static func completed(_ search: ChatSearch) -> ChatSearch {
        var search = search
        search.isComplete = true
        return search
    }

    fileprivate static func settled(_ use: ChatToolUse) -> ChatToolUse {
        guard use.state == .running else { return use }
        var use = use
        use.state = .failed
        return use
    }
}

/// Why the composer would not take another file; the limits are `AIAttachmentBudget`'s.
enum ChatAttachmentRefusal: Equatable, Sendable {
    case count
    case size
    case textTooLong(limit: Int)
    case undecodable
    case emptySubtitle
    case unreadable
    case unsupported(String)
    case imagesUnsupported
    case documentsUnsupported
    case noWebPage
    case emptyWebPage
    case webPageTooLong(limit: Int)
    case webPageUnreadable
    case webPageStale
    case screenshotFailed
    case screenshotStale
    case contentTooLong(limit: Int)
    case emptyContent
    case fileMissing
    case imageMissing
    case chatChanged

    var message: String {
        switch self {
        case .count:
            return String(
                localized: "\(AIAttachmentBudget.maxCount) attachments is all one message can carry.")
        case .size: return String(localized: "This file is too large to attach.")
        case .textTooLong(let bytes):
            let limit = bytes / 1_024
            return String(localized: "That text file is too big to attach — \(limit) KB is the limit.")
        case .undecodable: return String(localized: "That file isn't text Bellpull can read.")
        case .emptySubtitle: return String(localized: "That subtitle file has no text in it.")
        case .unreadable: return String(localized: "That file could not be read.")
        case .unsupported(""): return String(localized: "Only images, PDFs and text files can be attached.")
        case .unsupported(let ext):
            return String(localized: "Can't attach .\(ext) files — only images, PDFs and text.")
        case .imagesUnsupported:
            return String(localized: "This model can't read images. Switch model to attach one.")
        case .documentsUnsupported:
            return String(localized: "This model can't read PDFs. Switch model or paste the text.")
        case .noWebPage: return String(localized: "Safari has no web page open.")
        case .emptyWebPage: return String(localized: "That web page has no text to attach.")
        case .webPageTooLong(let bytes):
            let limit = bytes / 1_024
            return String(localized: "That web page is too long to attach — \(limit) KB is the limit.")
        case .webPageUnreadable: return String(localized: "Safari's page could not be read.")
        case .webPageStale:
            return String(localized: "That page was still loading and did not make it into the chat.")
        case .screenshotFailed: return String(localized: "The screenshot could not be taken.")
        case .screenshotStale:
            return String(localized: "The chat changed, so the screenshot was not attached.")
        case .contentTooLong(let bytes):
            let limit = bytes / 1_024
            return String(localized: "That text is too long to attach — \(limit) KB is the limit.")
        case .emptyContent: return String(localized: "There is no text to attach.")
        case .fileMissing: return String(localized: "That file has moved or been deleted.")
        case .imageMissing: return String(localized: "That image is no longer available.")
        case .chatChanged: return String(localized: "The chat changed, so nothing was attached.")
        }
    }
}

extension ChatMessage {
    /// Staged again as they were sent. A picture keeps no name, and its preview follows.
    fileprivate var attachments: [ChatAttachment] {
        images.map {
            ChatAttachment(payload: .image($0), name: String(localized: "Image"), preview: nil)
        } + documents.map { ChatAttachment(payload: .document($0), name: $0.name, preview: nil) }
    }
}

/// A staged file with the name and preview the chip shows; neither ever goes on the wire.
struct ChatAttachment: Identifiable, Equatable, Sendable {
    /// One staged list holds all three, so every lifetime rule applies to them alike.
    enum Payload: Equatable, Sendable {
        case image(AIImage)
        case document(AIDocument)

        var byteCount: Int {
            switch self {
            case .image(let image): return image.data.count
            case .document(let document): return document.data.count
            }
        }
    }

    let id = UUID()
    let payload: Payload
    let name: String
    /// A ~40px PNG, about a kilobyte: six cost less to decode than one keystroke's re-render.
    /// A picture staged again from a sent question gets it a moment later.
    fileprivate(set) var preview: Data?

    var image: AIImage? {
        guard case .image(let image) = payload else { return nil }
        return image
    }

    var document: AIDocument? {
        guard case .document(let document) = payload else { return nil }
        return document
    }

    var kind: AIAttachmentPolicy.Kind {
        switch payload {
        case .image: return .image
        case .document(let document):
            return document.mimeType == AIAttachmentPolicy.pdfMIMEType ? .pdf : .text
        }
    }
}
