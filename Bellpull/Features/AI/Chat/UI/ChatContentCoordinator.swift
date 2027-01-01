import Foundation

/// Takes what was found in a list to a chat: from the list itself, or picked for a chat already open.
@MainActor
final class ChatContentCoordinator {
    struct Host {
        var isEnabled: () -> Bool
        /// Whether a chat with this model, nil for the default, may be sent this kind of file.
        var mayRead: (AIAttachmentPolicy.Kind, AIModelSelection?) -> Bool
        /// This visit to the screen being acted on, nil with the palette closed; leaving it drops what is
        /// being read, even for someone who comes back.
        var screenVisit: () -> UUID?
        /// The pick the palette is on, if any.
        var currentPick: () -> UUID?
        /// Quick AI's unsent line while the palette still holds one.
        var typedLine: () -> String?
        var show: (_ line: String) -> Void
        var openPicker: (ChatContentSource) -> UUID
        /// Back to the chat the pick was for.
        var closePicker: (_ toQuickAI: Bool) -> Void
        var refuse: (ChatAttachmentRefusal) -> Void
    }

    private struct Pick {
        let id: UUID
        let chat: AIChatState
        let isForQuickAI: Bool
        /// Moves on when the chat is emptied or another conversation takes its place.
        let generation: Int
    }

    private struct Reading {
        let id: UUID
        let task: Task<Void, Never>
        let isWanted: () -> Bool
    }

    private let chats: AIChatSurfacesState
    private let read: (ChatContent) async -> ChatAttachmentReader.Outcome
    private let host: Host
    private var picking: Pick?
    /// One at a time: a second press would attach the same thing twice.
    private var reading: Reading?

    init(
        chats: AIChatSurfacesState, read: @escaping (ChatContent) async -> ChatAttachmentReader.Outcome,
        host: Host
    ) {
        self.chats = chats
        self.read = read
        self.host = host
    }

    /// From a list: it goes to a Quick AI chat with no messages yet. Cancelling the task gives it up.
    @discardableResult
    func ask(_ content: ChatContent) -> Task<Void, Never>? {
        let visit = host.screenVisit()
        return start(
            content, model: chats.newQuickAIModel, isWanted: { [host] in host.screenVisit() == visit }
        ) { [self] attachment in
            let (keepsLine, refusal) = chats.attachInNewQuickAIChat(attachment)
            host.show(keepsLine ? host.typedLine() ?? "" : "")
            if let refusal { host.refuse(refusal) }
        }
    }

    /// From a chat's attach menu: the next thing chosen in the list goes to that chat.
    func pick(from source: ChatContentSource, for chat: AIChatState) {
        guard host.isEnabled() else { return }
        let isForQuickAI = chat === chats.quickAI
        picking = Pick(
            id: host.openPicker(source), chat: chat, isForQuickAI: isForQuickAI,
            generation: chat.stagingGeneration)
    }

    /// The choice itself.
    @discardableResult
    func attach(_ content: ChatContent) -> Task<Void, Never>? {
        guard let picking, picking.id == host.currentPick() else { return nil }
        return start(
            content, model: picking.chat.session.model,
            isWanted: { [host] in host.currentPick() == picking.id }
        ) { [self] attachment in
            guard isInPlace(picking) else {
                end(picking)
                return host.refuse(.chatChanged)
            }
            if let refusal = picking.chat.attach(attachment) { return host.refuse(refusal) }
            end(picking)
        }
    }

    private func isInPlace(_ pick: Pick) -> Bool {
        pick.chat === (pick.isForQuickAI ? chats.quickAI : chats.window)
            && pick.chat.stagingGeneration == pick.generation
    }

    private func end(_ pick: Pick) {
        picking = nil
        host.closePicker(pick.isForQuickAI)
    }

    /// `isWanted` turns false once the reader has moved on, which drops what is being read.
    private func start(
        _ content: ChatContent, model: AIModelSelection?, isWanted: @escaping () -> Bool,
        deliver: @escaping @MainActor (ChatAttachment) -> Void
    ) -> Task<Void, Never>? {
        guard host.isEnabled() else { return nil }
        if let reading {
            guard reading.task.isCancelled || !reading.isWanted() else { return nil }
            // A file on a volume that no longer answers would otherwise hold up every later one.
            reading.task.cancel()
            self.reading = nil
        }
        if let kind = content.kind, !host.mayRead(kind, model) {
            host.refuse(kind == .pdf ? .documentsUnsupported : .imagesUnsupported)
            return nil
        }
        let id = UUID()
        let task = Task {
            defer { if reading?.id == id { reading = nil } }
            let outcome = await read(content)
            guard !Task.isCancelled, host.isEnabled(), isWanted() else { return }
            switch outcome {
            case .failed(let refusal): host.refuse(refusal)
            case .staged(let item):
                deliver(ChatAttachment(payload: item.payload, name: item.name, preview: item.preview))
            }
        }
        reading = Reading(id: id, task: task, isWanted: isWanted)
        return task
    }
}
