import SwiftUI

struct SafariCommandSettings: View {
    @Environment(AppCore.self) private var core
    @Environment(RaycastExtensionLibrary.self) private var library
    @State private var confirming = false
    @State private var askingAI = false
    @State private var failed = false
    private static let owner = RaycastBundledExtensions.app.safari

    var body: some View {
        let store = core.nativeExtensions
        Section {
            if store.safariGrant == nil {
                Button("Approve Safari…") { confirming = true }
            } else {
                Button("Revoke Safari", role: .destructive) { change(false) }
            }
            if let owner = Self.owner { NativeCommandSettings(owner: owner) }
            DisclosureGroup("Safari Preferences") {
                Picker("Browser", selection: selection("safariAppIdentifier", fallback: "Safari")) {
                    Text(verbatim: "Safari").tag("Safari")
                    Text(verbatim: "Safari Technology Preview").tag("Safari Technology Preview")
                }
                Toggle("Search using pinyin", isOn: flag("enablePinyin", fallback: false))
                Toggle("Fuzzy search", isOn: flag("enableFuzzySearch", fallback: true))
                Toggle("Include iCloud tabs", isOn: flag("areRemoteTabsUsed", fallback: true))
                Picker("Fallback search", selection: selection("fallbackSearchType", fallback: "search")) {
                    Text("Search in Safari").tag("search")
                    Text("Search History").tag("searchHistory")
                }
                Toggle("Group by reading status", isOn: flag("groupByStatus", fallback: true))
                Toggle("Hide read items", isOn: flag("hideReadItems", fallback: false))
                Toggle("Clean up copied link titles with AI", isOn: Binding(
                    get: { store.safariAIEnabled },
                    set: { enabled in
                        if enabled { askingAI = true } else { changeAI(false) }
                    }))
                    .disabled(store.safariGrant == nil)
            }
        } header: {
            Text(verbatim: "Safari")
        }
        .confirmationDialog("Allow Safari commands?", isPresented: $confirming) {
            Button("Approve Safari") { change(true) }
        } message: {
            Text("Commands can read browsing data, control Safari and use the clipboard. macOS permissions and AI title cleanup are separate.")
        }
        .confirmationDialog("Send page titles to AI?", isPresented: $askingAI) {
            Button("Enable Title Cleanup") { changeAI(true) }
        } message: {
            Text("Copy Title as Link sends only the current page title to Bellpull’s default AI model. The title may contain private information.")
        }
        .alert("Couldn’t save Safari approval", isPresented: $failed) { Button("OK") {} }
    }

    private func selection(_ key: String, fallback: String) -> Binding<String> {
        Binding(get: {
            let value = library.preference(extension: "safari", key: key)?.stringValue ?? fallback
            return value == "Search" ? "search" : value
        }, set: { library.setPreference(extension: "safari", key: key, value: .string($0)) })
    }

    private func flag(_ key: String, fallback: Bool) -> Binding<Bool> {
        Binding(get: { library.preference(extension: "safari", key: key)?.boolValue ?? fallback },
                set: { library.setPreference(extension: "safari", key: key, value: .bool($0)) })
    }

    private func change(_ approved: Bool) {
        do { try core.nativeExtensions.approveSafari(approved) }
        catch { failed = true }
    }

    private func changeAI(_ enabled: Bool) {
        do { try core.nativeExtensions.allowSafariAI(enabled) }
        catch { failed = true }
    }
}
