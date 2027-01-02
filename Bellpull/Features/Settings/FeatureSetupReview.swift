import SwiftUI

struct FeatureSetupReview: View {
    let features: Set<SetupFeature>
    var expansion: Binding<Bool>?
    let showSettings: (SettingsTab, SettingsTarget?) -> Void
    @Environment(SnippetCoordinator.self) private var snippets
    @Environment(AppCore.self) private var core
    @Environment(AppSettings.self) private var settings
    @Environment(VisibilityStore.self) private var visibility
    @Environment(HotKeyManager.self) private var hotKeys
    @Environment(MainAppLink.self) private var mainApp
    @Environment(\.controlActiveState) private var activeState
    @State private var hasAppControl = false

    private var fileStatus: FileIndexer.Status { mainApp.status.fileIndex }

    private var pending: [SetupFeature] {
        features.filter { feature in
            feature.needsReview(
                settings: settings, visibility: visibility, hasAppControl: hasAppControl,
                fileIndex: fileStatus, hyperKey: mainApp.status.hyperKey.status,
                modifierTapsNeedAccessibility: hotKeys.modifierTapMonitor.needsAccessibility,
                uuidApproved: core.nativeExtensions.uuidApproved, speedtestApproved: core.nativeExtensions.speedtestApproved,
                safariApproved: core.nativeExtensions.safariGrant != nil, imageApproved: core.nativeExtensions.imageGrant != nil)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        let remaining = pending
        Group {
            if !remaining.isEmpty {
                if let expansion {
                    DisclosureGroup("Finish setup on this Mac", isExpanded: expansion) {
                        rows(remaining)
                    }
                } else {
                    Text("Finish setup on this Mac").font(.headline)
                    rows(remaining)
                }
            }
        }
        .onChange(of: activeState, initial: true) { _, _ in refreshAccess() }
        .onChange(of: features) { refreshAccess() }
    }

    private func refreshAccess() {
        if !features.isDisjoint(with: [.pane(.snippets), .pane(.windowManagement)]) {
            hasAppControl = Permissions.isAccessibilityTrusted()
        }
    }

    private func rows(_ remaining: [SetupFeature]) -> some View {
        ForEach(remaining, id: \.self) { feature in
            if feature == .hyperKey, settings.hyperKey == .none {
                HyperKeyPicker { Text("Hyper Key") }
            } else if feature.needsSetup(
                settings: settings, visibility: visibility, uuidApproved: core.nativeExtensions.uuidApproved,
                speedtestApproved: core.nativeExtensions.speedtestApproved,
                safariApproved: core.nativeExtensions.safariGrant != nil, imageApproved: core.nativeExtensions.imageGrant != nil
            ) {
                LabeledContent {
                    switch feature {
                    case .pane(.snippets):
                        Button("Set Up…") { snippets.setSnippetsEnabled(true) }
                    case .pane(.notes):
                        Button("Turn On") { settings.notesEnabled = true }
                    case .pane(.windowManagement):
                        Button("Turn On") { settings.windowManagementEnabled = true }
                    case .pane(.fileSearch):
                        Button("Turn On") { settings.fileSearchEnabled = true }
                    default:
                        setupButton(feature)
                    }
                } label: {
                    Text(feature.title)
                    if feature == .pane(.fileSearch) {
                        Text("Indexes your disk for instant results. Needs Full Disk Access.")
                    } else if feature == .pane(.snippets) {
                        Text("Review keystroke access before using snippet keywords.")
                    }
                }
            } else if feature == .pane(.fileSearch) {
                if fileStatus == .needsAccess {
                    LabeledContent("Full Disk Access") {
                        Button("Set Up…") { showSettings(.fileSearch, .section(.fileSearchFullDiskAccess)) }
                    }
                }
                if !settings.fileSearchShowInLauncher {
                    LabeledContent("Include file results in the launcher") {
                        Button("Turn On") { settings.fileSearchShowInLauncher = true }
                    }
                }
            } else if feature == .hyperKey {
                LabeledContent(feature.title) { setupButton(feature) }
            } else {
                LabeledContent(feature.title) {
                    Button("Grant Access…") {
                        showSettings(.permissions, .section(.permissionsAccessibility))
                    }
                }
            }
        }
        .buttonStyle(.bordered)
    }

    private func setupButton(_ feature: SetupFeature) -> some View {
        Button("Set Up…") {
            let (tab, target) = feature.destination
            showSettings(tab, target)
        }
        .accessibilityLabel("Set up \(feature.title)")
    }
}
