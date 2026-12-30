import SwiftUI

/// A pane of its own, but AI's switch, in the AI pane, decides whether it can be used.
struct ChatPresetsSettingsView: View {
    @Environment(AppCore.self) private var core
    @Environment(AppSettings.self) private var appSettings
    @Environment(SettingsNavigationState.self) private var navigation

    var body: some View {
        Form {
            if !appSettings.aiEnabled {
                Section {
                    SettingsRow(
                        title: String(localized: "Tinycast AI is off"),
                        subtitle: String(localized: "Turn on AI to use chat presets.")
                    ) {
                        Button("AI Settings…") { navigation.select(.ai) }
                    }
                }
            }
            ChatPresetsSection()
                .settingsEnabled(appSettings.aiEnabled)
            SubtitlePresetSection()
                .settingsEnabled(appSettings.aiEnabled)
        }
        .formStyle(.grouped)
        .settingsScrollTarget(.chatPresets)
        // Provider status names a preset's model and fills the editor's model list.
        .onAppear { core.applyInstalledAILifecycle() }
        .onChange(of: appSettings.aiEnabled) { core.applyInstalledAILifecycle() }
    }
}
