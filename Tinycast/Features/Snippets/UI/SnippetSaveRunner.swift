import Foundation

/// Owns a snippet's save, so leaving its form neither cancels nor repeats the write.
@MainActor
final class SnippetSaveRunner {
    private let write: @MainActor (_ record: StoredSnippet?, _ snippet: Snippet) async throws -> Void
    private let onSaved: @MainActor (SnippetEditorSession) -> Void
    private var saves: [ObjectIdentifier: Task<Void, Never>] = [:]

    init(
        write: @escaping @MainActor (_ record: StoredSnippet?, _ snippet: Snippet) async throws -> Void,
        onSaved: @escaping @MainActor (SnippetEditorSession) -> Void
    ) {
        self.write = write
        self.onSaved = onSaved
    }

    @discardableResult
    func save(_ session: SnippetEditorSession) -> Task<Void, Never>? {
        guard session.canSave else { return nil }
        session.saveState = .saving
        let (record, snippet) = (session.record, session.snippet)
        let key = ObjectIdentifier(session)
        let save = Task {
            defer { saves[key] = nil }
            do {
                try await write(record, snippet)
                session.saveState = .idle
                onSaved(session)
            } catch {
                session.saveState = .failed(error.localizedDescription)
            }
        }
        saves[key] = save
        return save
    }
}
