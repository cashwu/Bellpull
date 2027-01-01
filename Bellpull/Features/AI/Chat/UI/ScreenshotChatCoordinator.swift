import Foundation

/// Attaches a picture of part of the screen to a chat, for the reader to ask about.
@MainActor
final class ScreenshotChatCoordinator {
    struct Host {
        var isEnabled: () -> Bool
        /// Whether a chat with this model, nil for the default, may be sent images.
        var mayReadImages: (AIModelSelection?) -> Bool
        /// Quick AI's unsent line while its screen still holds one.
        var typedLine: () -> String?
        var closePalette: () -> Void
        var show: (_ line: String) -> Void
        /// Brings Quick AI back as it was, if this is still its chat.
        var reopen: (AIChatState) -> Void
        var refuse: (ChatAttachmentRefusal) -> Void
        var explainAccess: () -> Void
    }

    /// Quick AI is hidden for the selection and comes back after it, so its screen and line are kept.
    private(set) var holdsQuickAI = false

    private let chats: AIChatSurfacesState
    private let access: ScreenCaptureAccess
    private let tool: ScreenCaptureTool
    private let host: Host
    /// One at a time: a second press would put another selection over the first.
    private var capturing: Task<Void, Never>?

    init(chats: AIChatSurfacesState, access: ScreenCaptureAccess, tool: ScreenCaptureTool, host: Host) {
        self.chats = chats
        self.access = access
        self.tool = tool
        self.host = host
    }

    /// The command: the picture goes to a Quick AI chat with no messages yet.
    @discardableResult
    func ask() -> Task<Void, Never>? {
        guard host.isEnabled(), capturing == nil else { return nil }
        let typed = host.typedLine()
        host.closePalette()
        guard mayCapture(for: chats.newQuickAIModel) else { return nil }
        return start { [self] in
            let taken = await picture()
            guard host.isEnabled() else { return }
            switch taken {
            case .picture(let picture):
                let (keepsLine, refusal) = chats.attachInNewQuickAIChat(picture)
                // The closed palette may have forgotten the line meanwhile, or been opened and typed into.
                host.show(keepsLine ? host.typedLine() ?? typed ?? "" : "")
                if let refusal { host.refuse(refusal) }
            case .cancelled: break
            case .failed: host.refuse(.screenshotFailed)
            }
        }
    }

    /// The attach menus: the picture goes to the chat the menu is on.
    @discardableResult
    func attach(to chat: AIChatState) -> Task<Void, Never>? {
        guard host.isEnabled(), capturing == nil, mayCapture(for: chat.session.model) else { return nil }
        let generation = chat.stagingGeneration
        let returnsToQuickAI = chat === chats.quickAI
        chat.stagingReads += 1
        // Before the palette closes, which would otherwise start forgetting its screen.
        holdsQuickAI = returnsToQuickAI
        host.closePalette()
        return start { [self] in
            let taken = await picture()
            chat.stagingReads -= 1
            if returnsToQuickAI { host.reopen(chat) }
            holdsQuickAI = false
            guard host.isEnabled() else { return }
            switch taken {
            case .picture(let picture):
                // Sent, cleared or replaced on screen while the selection was up.
                guard generation == chat.stagingGeneration, chats.shows(chat) else {
                    return host.refuse(.screenshotStale)
                }
                if let refusal = chat.attach(picture) { host.refuse(refusal) }
            case .cancelled: break
            case .failed: host.refuse(.screenshotFailed)
            }
        }
    }

    private func mayCapture(for model: AIModelSelection?) -> Bool {
        guard host.mayReadImages(model) else {
            host.refuse(.imagesUnsupported)
            return false
        }
        switch access.status {
        case .granted: return true
        case .notAsked: access.ask()
        case .denied: host.explainAccess()
        }
        return false
    }

    private func start(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let task = Task {
            await work()
            capturing = nil
        }
        capturing = task
        return task
    }

    private enum Taken {
        case picture(ChatAttachment)
        case cancelled
        case failed
    }

    private func picture() async -> Taken {
        switch await tool.capture() {
        case .cancelled: return .cancelled
        case .failed: return .failed
        case .picture(let data):
            let read = await Task.detached(priority: .userInitiated) { ChatAttachmentReader.image(data) }.value
            guard case .staged(let item) = read else { return .failed }
            return .picture(ChatAttachment(payload: item.payload, name: item.name, preview: item.preview))
        }
    }
}
