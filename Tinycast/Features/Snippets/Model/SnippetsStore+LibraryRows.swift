import Foundation

extension SnippetsStore {
    /// The settings library lists disabled snippets too, and pins keep their place by name.
    func libraryRows(matching query: String) -> [StoredSnippet] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return snippets }
        return snippets.filter { record in
            record.snippet.name.localizedCaseInsensitiveContains(query)
                || record.snippet.keyword?.localizedCaseInsensitiveContains(query) == true
                || record.fileURL.lastPathComponent.localizedCaseInsensitiveContains(query)
        }
    }
}
