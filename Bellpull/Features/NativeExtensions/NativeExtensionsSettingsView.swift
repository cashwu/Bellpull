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
            SafariCommandSettings()
            ImageModificationSettings()
            UUIDGeneratorSettings()
            SpeedtestSettings()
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

private struct UUIDGeneratorSettings: View {
    @Environment(AppCore.self) private var core
    @Environment(RaycastExtensionLibrary.self) private var library
    @State private var confirming = false
    @State private var failed = false
    @State private var preferencesReady = false
    @State private var readFailed = false
    private let name = "uuid-generator"
    private static let owner = RaycastBundledExtensions.app.uuidGenerator

    var body: some View {
        let store = core.nativeExtensions
        Section {
            if store.uuidApproved {
                Button("Revoke UUID Generator", role: .destructive) { change(false) }
            } else {
                Button("Approve UUID Generator…") { confirming = true }
            }
            if let owner = Self.owner { NativeCommandSettings(owner: owner) }
            if preferencesReady {
                Toggle("Uppercase Letters", isOn: flag("upperCaseLetters"))
                Toggle("Base32 Encoding for UUID v7", isOn: flag("base32Encoding"))
                TextField("UUID v5 Namespace", text: text("uuidNamespace", fallback: ""))
                Picker("Default Action", selection: text("defaultAction", fallback: "copy")) {
                    Text("Copy").tag("copy")
                    Text("Paste").tag("paste")
                }
            } else if readFailed {
                Text("Couldn’t read or save UUID history.")
            }
        } header: {
            Text("UUID Generator")
        } footer: {
            Text("Built in. Approval enables nine commands independently of Raycast Extensions.")
        }
        .task {
            do {
                try await library.prepareUUID()
                preferencesReady = true
            } catch {
                if !Task.isCancelled { readFailed = true }
            }
        }
        .confirmationDialog("Allow UUID Generator to run?", isPresented: $confirming) {
            Button("Approve UUID Generator") { change(true) }
        } message: {
            Text("This built-in extension runs outside the sandbox. It can copy or paste identifiers and store history on this Mac.")
        }
        .alert("Couldn’t save UUID Generator approval", isPresented: $failed) {
            Button("OK") {}
        }
    }

    private func flag(_ key: String) -> Binding<Bool> {
        Binding(get: { library.preference(extension: name, key: key) == .bool(true) },
                set: { library.setPreference(extension: name, key: key, value: .bool($0)) })
    }

    private func text(_ key: String, fallback: String) -> Binding<String> {
        Binding(get: { library.preference(extension: name, key: key)?.jsonValue as? String ?? fallback },
                set: { library.setPreference(extension: name, key: key, value: .string($0)) })
    }

    private func change(_ approved: Bool) {
        do { try core.nativeExtensions.approveUUID(approved) }
        catch { failed = true }
    }
}

struct NativeCommandSettings: View {
    @Environment(VisibilityStore.self) private var visibility
    let owner: InstalledRaycastExtension

    var body: some View {
        DisclosureGroup("Commands") {
            RaycastExtensionIconRow(installed: owner)
            ForEach(owner.manifest.commands, id: \.name) { command in
                let entry = owner.launcherEntry(for: command)
                LabeledContent {
                    AliasField(entry: entry).settingsEnabled(visibility.isItemVisible(entry))
                    ShortcutRecorder(action: .raycastCommand(entryID: entry.id))
                    LauncherVisibilityToggle(entry: entry)
                } label: {
                    Text(verbatim: command.displayTitle(owner: owner.id))
                }
            }
        }
    }
}

private struct SpeedtestSettings: View {
    @Environment(AppCore.self) private var core
    @Environment(RaycastExtensionLibrary.self) private var library
    @State private var confirming = false
    @State private var failed = false
    private static let owner = RaycastBundledExtensions.app.speedtest

    var body: some View {
        Section {
            if core.nativeExtensions.speedtestApproved {
                Button("Revoke Speedtest", role: .destructive) { change(false) }
            } else {
                Button("Approve Speedtest…") { confirming = true }
            }
            if let owner = Self.owner { NativeCommandSettings(owner: owner) }
            DisclosureGroup("Speed Test History") {
                let size = preference("historySize", "50")
                Picker("Saved tests", selection: size) {
                    Text("Off").tag("0")
                    ForEach(["10", "50", "100"], id: \.self) { Text(verbatim: $0).tag($0) }
                    Text("Custom").tag("custom")
                }
                if size.wrappedValue == "custom" {
                    TextField("Tests to keep (1–1000)", text: preference("historyCustomSize", "50"))
                }
                TextField("Days to keep (0–3650, 0 for unlimited)", text: preference("historyRetentionDays", "0"))
            }
            DisclosureGroup("Ookla policies") {
                Link("License agreement", destination: URL(string: "https://www.speedtest.net/about/eula")!)
                Link("Terms of use", destination: URL(string: "https://www.speedtest.net/about/terms")!)
                Link("Privacy policy", destination: URL(string: "https://www.speedtest.net/about/privacy")!)
            }
        } header: {
            Text(verbatim: "Speedtest")
        } footer: {
            Text("Live speed tests are unavailable pending licensing review.")
        }
        .confirmationDialog("Allow Speedtest to run?", isPresented: $confirming) {
            Button("Approve Speedtest") { change(true) }
        } message: {
            Text("Allows access to local speed test history. Running a test requires separate consent.")
        }
        .alert("Couldn’t save Speedtest approval", isPresented: $failed) { Button("OK") {} }
    }

    private func preference(_ key: String, _ fallback: String) -> Binding<String> {
        Binding(get: { library.preference(extension: "speedtest", key: key)?.jsonValue as? String ?? fallback },
                set: { library.setPreference(extension: "speedtest", key: key, value: .string($0)) })
    }

    private func change(_ approved: Bool) {
        do { try core.nativeExtensions.approveSpeedtest(approved) }
        catch { failed = true }
    }
}
