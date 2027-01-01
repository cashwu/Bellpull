import Foundation

/// The notes offered to a chat, apart from the note window's own list and search.
@MainActor
@Observable
final class NotePickerSession {
    typealias Find = @MainActor (String) async -> Result<[NoteSummary], NotesRepository.Failure>

    /// What was found last, and for which query; nil until the first answer.
    private var found: (query: String, result: Result<[NoteSummary], NotesRepository.Failure>)?
    @ObservationIgnored private var query = ""
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private let find: Find

    init(debounce: Duration = .milliseconds(120), find: @escaping Find) {
        self.debounce = debounce
        self.find = find
    }

    var notes: [NoteSummary] { (try? found?.result.get()) ?? [] }

    var failure: NotesRepository.Failure? {
        guard case .failure(let failure) = found?.result else { return nil }
        return failure
    }

    var isLoaded: Bool { found != nil }

    /// The list stays up while the next one is searched for, and must not be acted on.
    func isCurrent(for query: String) -> Bool { found?.query == query }

    /// On every opening, as the notes may have changed since.
    func open() {
        load("", after: .zero)
    }

    func search(_ text: String) {
        guard text != query else { return }
        load(text, after: debounce)
    }

    func reset() {
        task?.cancel()
        task = nil
        query = ""
        if found != nil { found = nil }
    }

    func waitUntilSettled() async {
        await task?.value
    }

    private func load(_ text: String, after delay: Duration) {
        query = text
        task?.cancel()
        task = Task { [weak self, find] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            let result = await find(text)
            guard !Task.isCancelled else { return }
            self?.found = (text, result)
        }
    }
}
