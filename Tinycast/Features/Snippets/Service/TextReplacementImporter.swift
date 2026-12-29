import Foundation

/// Imports macOS text replacements: reads what there is to offer, then writes what was agreed to.
@MainActor
struct TextReplacementImporter {
    struct Offer: Equatable {
        private static let namedCount = 5

        let snippets: [Snippet]
        /// How many more there were whose keyword a snippet, or one before them in the list, already has.
        let skipped: Int

        /// What the question lists: the first few names, a line each, then how many more.
        var summary: String {
            var lines = snippets.prefix(Self.namedCount).map(\.name)
            let others = snippets.count - lines.count
            if others > 0 { lines.append(String(localized: "and \(others) more.")) }
            return lines.joined(separator: "\n")
        }
    }

    /// Why nothing was imported, as an alert shows it.
    struct Problem: Error, Equatable {
        let title: String
        let message: String

        static var noReplacements: Problem {
            Problem(
                title: String(localized: "Nothing to Import"),
                message: String(localized: "System Settings › Keyboard has no text replacements to import."))
        }

        static var everyKeywordUsed: Problem {
            Problem(
                title: String(localized: "Nothing to Import"),
                message: String(localized: "Every text replacement’s keyword is already used by a snippet."))
        }

        static func failed(_ message: String) -> Problem {
            Problem(title: String(localized: "Import Failed"), message: message)
        }
    }

    let store: SnippetsStore
    let showMessage: @MainActor (String, DialogTone) -> Void
    var systemReplacements: @MainActor () -> Any? = {
        UserDefaults.standard.object(forKey: TextReplacementImport.preferenceKey)
    }

    func offer() async -> Result<Offer, Problem> {
        let replacements = TextReplacementImport.parse(systemReplacements())
        guard !replacements.isEmpty else { return .failure(.noReplacements) }
        // Without the whole library, a keyword already in use would look free.
        guard await store.refresh() else {
            guard case .failed(let message) = store.state else { return .failure(.failed("")) }
            return .failure(.failed(message))
        }
        let snippets = replacements.withUnusedKeywords(besides: store.snippets.map(\.snippet))
        guard !snippets.isEmpty else { return .failure(.everyKeywordUsed) }
        return .success(Offer(snippets: snippets, skipped: replacements.count - snippets.count))
    }

    /// Nil once imported, which it reports itself.
    func add(_ offer: Offer) async -> Problem? {
        let added: Int
        do {
            added = try await store.importSnippets(offer.snippets, skippingUsedKeywords: true).count
        } catch {
            return .failed(error.localizedDescription)
        }
        guard added > 0 else { return .everyKeywordUsed }
        let skipped = offer.skipped + offer.snippets.count - added
        showMessage(
            skipped == 0
                ? String(localized: "Imported \(added) snippets.")
                : String(
                    localized: "Imported \(added) snippets. Skipped \(skipped) whose keyword is already in use."),
            .success)
        return nil
    }
}
