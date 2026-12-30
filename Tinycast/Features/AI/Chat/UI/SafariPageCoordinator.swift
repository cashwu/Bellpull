import Foundation

/// Attaches the page in front in Safari to a chat, for both chat surfaces.
@MainActor
final class SafariPageCoordinator {
    private let reader: SafariPageReader
    private let isShown: (AIChatState) -> Bool
    private let refuse: (ChatAttachmentRefusal) -> Void
    private let denied: () -> Void
    /// macOS's question is up, which hides the palette; Quick AI needs its screen and line kept if it
    /// was the one asking.
    private(set) var isAsking = false
    /// Chats a page is on its way to; macOS's question can stay up for minutes.
    private var reading: Set<ObjectIdentifier> = []
    /// One read at a time: the next chat's waits, so macOS never asks twice at once.
    private var lastRead: Task<SafariPageReader.Outcome, Never>?

    init(
        reader: SafariPageReader, isShown: @escaping (AIChatState) -> Bool,
        refuse: @escaping (ChatAttachmentRefusal) -> Void, denied: @escaping () -> Void
    ) {
        self.reader = reader
        self.isShown = isShown
        self.refuse = refuse
        self.denied = denied
    }

    /// `afterAsking` runs once macOS's question is answered, since the question closes the palette.
    func attach(to chat: AIChatState, afterAsking: @escaping () -> Void = {}) async {
        guard reading.insert(ObjectIdentifier(chat)).inserted else { return }
        let generation = chat.stagingGeneration
        chat.stagingReads += 1
        defer {
            chat.stagingReads -= 1
            reading.remove(ObjectIdentifier(chat))
        }
        let read = Task { [earlier = lastRead] in
            _ = await earlier?.value
            return await self.read(afterAsking: afterAsking)
        }
        lastRead = read
        switch await read.value {
        case .page(let page):
            let document = await Self.document(page)
            // Sent, cleared or replaced on screen while the page was on its way.
            guard generation == chat.stagingGeneration, isShown(chat) else { return refuse(.webPageStale) }
            if let refusal = stage(document, in: chat) { refuse(refusal) }
        case .noPage: refuse(.noWebPage)
        case .denied: denied()
        case .failed: refuse(.webPageUnreadable)
        }
    }

    private func read(afterAsking: () -> Void) async -> SafariPageReader.Outcome {
        var access = await reader.access(false)
        if access == .undecided {
            isAsking = true
            access = await reader.access(true)
            afterAsking()
            isAsking = false
        }
        return switch access {
        case .allowed: await reader.page()
        case .notRunning: .noPage
        case .undecided, .denied: .denied
        case .failed: .failed
        }
    }

    /// Off the main actor: a page's text can run to megabytes before it is measured.
    @concurrent
    private static func document(_ page: SafariPageReader.Page) async -> AIDocument? {
        WebPageText.document(title: page.title, url: page.url, text: page.text)
    }

    private func stage(_ document: AIDocument?, in chat: AIChatState) -> ChatAttachmentRefusal? {
        guard let document else { return .emptyWebPage }
        let limit = AIAttachmentBudget.maxWebPageBytes
        guard document.data.count <= limit else { return .webPageTooLong(limit: limit) }
        return chat.attach(ChatAttachment(payload: .document(document), name: document.name, preview: nil))
    }
}
