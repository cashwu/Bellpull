import SwiftUI

struct NativeExtensionsSettingsView: View {
    @Environment(AppCore.self) private var core
    @State private var picking = false
    @State private var file: URL?
    @State private var failure: String?
    @State private var pending: NativeExtensionStore.Item?

    var body: some View {
        let store = core.nativeExtensions
        Form {
            Section {
                Button("Install or Update…") { picking = true }
                    .disabled(file != nil)
            } footer: {
                Text("Choose a signed .bellpull file. Updates require approval again.")
            }
            ForEach(store.items, id: \.generation) { item in
                LabeledContent {
                    if item.approved {
                        Button("Revoke") { change(false, item) }
                    } else {
                        Button("Approve…") { pending = item }
                    }
                } label: {
                    Text(verbatim: item.command).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { result in
            do { file = try result.get() } catch { failure = error.localizedDescription }
        }
        .task(id: file) {
            guard let file else { return }
            defer { self.file = nil }
            do { try await store.install(file) }
            catch is CancellationError {}
            catch { failure = error.localizedDescription }
        }
        .confirmationDialog(
            "Allow this extension to run without a sandbox?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            presenting: pending
        ) { item in
            Button("Approve") { change(true, item) }
        } message: { item in
            Text("Only approve \(item.command) if you trust it. It can access your files and the network.")
        }
        .alert("Couldn’t change native extensions", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") {}
        } message: {
            Text(verbatim: failure ?? "")
        }
    }

    private func change(_ approved: Bool, _ item: NativeExtensionStore.Item) {
        do { try core.nativeExtensions.setApproved(approved, for: item) }
        catch {
            failure = approved ? String(localized: "Couldn’t save approval. Check the extension list and storage permissions.")
                : String(localized: "Revocation failed. The extension may still run. Check storage permissions.")
        }
    }
}
