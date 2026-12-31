import SwiftUI

/// Which preset a chat gets when Finder sends it subtitle files.
struct SubtitlePresetSection: View {
    @Environment(AISettingsStore.self) private var settings
    @Environment(ChatPresetStore.self) private var store

    var body: some View {
        Section {
            Picker(selection: selection) {
                Text("None").tag(UUID?.none)
                ForEach(store.presets) { Text($0.name).tag(Optional($0.id)) }
            } label: {
                SettingsRowTitle(.chatPresets, "Subtitles from Finder")
                Text(
                    """
                    Right-click .srt or .vtt files in Finder and choose Send to Bellpull to start a \
                    chat with this preset.
                    """)
            }
        }
    }

    /// A preset that is gone shows as None, which is how a chat treats it.
    private var selection: Binding<UUID?> {
        Binding(
            get: { settings.subtitlePresetID.flatMap(store.preset(id:))?.id },
            set: { settings.subtitlePresetID = $0 })
    }
}
