import Foundation
import Observation

/// A draft as the launcher lists it.
struct EditorDraft: Identifiable, Equatable {
    let id: String
    let session: any EditorSession

    @MainActor
    init(session: any EditorSession) {
        id = "draft-\(UInt(bitPattern: ObjectIdentifier(session).hashValue))"
        self.session = session
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}

@MainActor
extension EditorDraft {
    var title: String {
        let name = session.draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? String(localized: "Untitled") : name
    }

    var kindLabel: String {
        guard session.itemID != nil else { return createCommand.name }
        return switch session.form {
        case .quicklinkEditor: String(localized: "Edit Quicklink")
        case .snippetEditor: String(localized: "Edit Snippet")
        case .customCommandEditor: String(localized: "Edit Custom Command")
        default: createCommand.name
        }
    }

    var tint: IconTint { createCommand.tint }

    private var createCommand: CommandID {
        switch session.form {
        case .quicklinkEditor: .createQuicklink
        case .snippetEditor: .createSnippet
        case .customCommandEditor: .createCustomCommand
        default: .createEvent
        }
    }
}

/// Owns every palette form that hasn't been saved, in memory only.
@MainActor
@Observable
final class EditorDrafts {
    struct Form<Session: EditorSession> {
        /// Off hides the feature's drafts without dropping them.
        let isOffered: @MainActor () -> Bool
        let show: @MainActor (Session) -> Void
    }

    /// Most recently opened first.
    private var sessions: [any EditorSession] = []
    private let quicklinks: Form<QuicklinkEditorSession>
    private let snippets: Form<SnippetEditorSession>
    private let events: Form<EventEditorSession>
    private let customCommands: Form<CustomCommandEditorSession>

    init(
        quicklinks: Form<QuicklinkEditorSession>, snippets: Form<SnippetEditorSession>,
        events: Form<EventEditorSession>, customCommands: Form<CustomCommandEditorSession>
    ) {
        self.quicklinks = quicklinks
        self.snippets = snippets
        self.events = events
        self.customCommands = customCommands
    }

    /// What the launcher lists: the drafts of every feature that is on.
    var listed: [EditorDraft] {
        sessions.filter { $0.isDraft && isOffered($0) }.map(EditorDraft.init)
    }

    /// The form to show: the item's own draft, or for a new one the latest of its kind.
    func open<Session: EditorSession>(
        _ form: PaletteMode, itemID: String?, make: () -> Session
    ) -> Session {
        let resumed = sessions.lazy.compactMap { $0 as? Session }.first {
            guard $0.form == form, $0.itemID == itemID else { return false }
            // An item being saved goes back to its form; a new form must not join a save.
            return $0.isDraft || (itemID != nil && $0.saveState == .saving)
        }
        return bringForward(resumed ?? make())
    }

    /// A form filled on opening, which starts a draft of its own beside any other.
    func openNew<Session: EditorSession>(_ session: Session) -> Session {
        bringForward(session)
    }

    /// Puts `session` first as its form opens, and forgets the forms left behind unchanged.
    @discardableResult
    func bringForward<Session: EditorSession>(_ session: Session) -> Session {
        sessions = [session] + sessions.filter { $0 !== session && ($0.isDraft || $0.saveState == .saving) }
        return session
    }

    /// Its coordinator brings it forward once the form can open.
    func show(_ draft: EditorDraft) {
        switch draft.session {
        case let session as QuicklinkEditorSession: quicklinks.show(session)
        case let session as SnippetEditorSession: snippets.show(session)
        case let session as EventEditorSession: events.show(session)
        case let session as CustomCommandEditorSession: customCommands.show(session)
        default: assertionFailure("a form with nothing to show it")
        }
    }

    func remove(_ session: any EditorSession) {
        sessions.removeAll { $0 === session }
    }

    /// `session` while it is still held here; nil once saved, discarded or forgotten.
    func held<Session: EditorSession>(_ session: Session?) -> Session? {
        guard let session, sessions.contains(where: { $0 === session }) else { return nil }
        return session
    }

    /// Asks, then drops the draft; false when kept, or when it stopped being one meanwhile.
    func discard(
        _ session: any EditorSession,
        confirm: @MainActor (_ title: String, _ message: String, _ symbol: String, _ action: String) async
            -> Bool
    ) async -> Bool {
        guard
            await confirm(
                String(localized: "Discard this draft?"), String(localized: "This can't be undone."),
                session.form.systemImage, String(localized: "Discard")),
            session.isDraft, sessions.contains(where: { $0 === session })
        else { return false }
        remove(session)
        return true
    }

    private func isOffered(_ session: any EditorSession) -> Bool {
        switch session {
        case is QuicklinkEditorSession: quicklinks.isOffered()
        case is SnippetEditorSession: snippets.isOffered()
        case is EventEditorSession: events.isOffered()
        case is CustomCommandEditorSession: customCommands.isOffered()
        default: false
        }
    }
}
