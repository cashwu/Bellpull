import SwiftUI

/// Settings › Snippets: copies the text replacements macOS keeps into the library.
struct TextReplacementImportRow: View {
    @Environment(SnippetCoordinator.self) private var coordinator
    // Kept apart from what they show, which must not blank while a sheet closes.
    @State private var isAsking = false
    @State private var isExplaining = false
    @State private var offer: TextReplacementImporter.Offer?
    @State private var problem: TextReplacementImporter.Problem?
    @State private var isWorking = false

    var body: some View {
        LabeledContent {
            Button("Import…", action: ask)
                .disabled(isWorking)
                .alert(problem?.title ?? "", isPresented: $isExplaining, presenting: problem) { _ in
                    Button("OK") {}
                } message: { problem in
                    Text(problem.message)
                }
        } label: {
            SettingsRowTitle(.snippetsLibrary, "Import Text Replacements")
            Text("From System Settings › Keyboard. Keywords already in use are skipped.")
        }
        .confirmationDialog(
            "Import \(offer?.snippets.count ?? 0) text replacements?",
            isPresented: $isAsking, titleVisibility: .visible, presenting: offer
        ) { offer in
            Button("Import") { add(offer) }
            Button("Cancel", role: .cancel) {}
        } message: { offer in
            Text(offer.summary)
        }
    }

    private func ask() {
        isWorking = true
        Task {
            switch await coordinator.textReplacements.offer() {
            case .success(let found):
                offer = found
                isAsking = true
            case .failure(let reason): explain(reason)
            }
            isWorking = false
        }
    }

    private func add(_ offer: TextReplacementImporter.Offer) {
        isWorking = true
        Task {
            if let reason = await coordinator.textReplacements.add(offer) { explain(reason) }
            isWorking = false
        }
    }

    private func explain(_ reason: TextReplacementImporter.Problem) {
        problem = reason
        isExplaining = true
    }
}
