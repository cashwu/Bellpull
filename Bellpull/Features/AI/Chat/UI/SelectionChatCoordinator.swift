import Foundation

/// Attaches the selected text to a Quick AI chat, for the reader to ask about.
@MainActor
final class SelectionChatCoordinator {
    typealias Reading = @MainActor () async throws -> String

    private let chats: AIChatSurfacesState
    private let isEnabled: () -> Bool
    private let startReading: () -> Reading
    private let typedLine: () -> String?
    private let show: (_ line: String) -> Void
    private let refuse: (String) -> Void
    private let needsAccessibility: (String) -> Void
    /// One at a time: a second press would borrow the same clipboard, and attach the text twice.
    private var asking: Task<Void, Never>?

    /// `startReading` settles whose selection it is and closes the palette before it returns.
    /// `typedLine` is Quick AI's unsent line while its screen still holds one.
    init(
        chats: AIChatSurfacesState, isEnabled: @escaping () -> Bool,
        startReading: @escaping () -> Reading, typedLine: @escaping () -> String?,
        show: @escaping (_ line: String) -> Void, refuse: @escaping (String) -> Void,
        needsAccessibility: @escaping (String) -> Void
    ) {
        self.chats = chats
        self.isEnabled = isEnabled
        self.startReading = startReading
        self.typedLine = typedLine
        self.show = show
        self.refuse = refuse
        self.needsAccessibility = needsAccessibility
    }

    @discardableResult
    func ask() -> Task<Void, Never>? {
        guard isEnabled(), asking == nil else { return nil }
        let typed = typedLine()
        let read = startReading()
        let task = Task {
            defer { asking = nil }
            do {
                let document = SelectedTextAttachment.document(try await read())
                guard isEnabled() else { return }
                // A picture alone, or only zero-width characters, leaves nothing to name it by.
                guard !document.name.isEmpty else { throw QuickActionFailure.noSelection }
                open(with: document, typed: typed)
            } catch let failure as QuickActionFailure where failure.opensAccessibilitySettings {
                needsAccessibility(failure.localizedDescription)
            } catch {
                refuse(error.localizedDescription)
            }
        }
        asking = task
        return task
    }

    private func open(with document: AIDocument, typed: String?) {
        let keepsChat = chats.quickAI.session.messages.isEmpty
        chats.newQuickAIChat()
        let refusal = chats.quickAI.attach(
            ChatAttachment(payload: .document(document), name: document.name, preview: nil))
        // The closed palette may have forgotten the line meanwhile, or been opened and typed into.
        show(keepsChat ? typedLine() ?? typed ?? "" : "")
        if let refusal { refuse(refusal.message) }
    }
}
