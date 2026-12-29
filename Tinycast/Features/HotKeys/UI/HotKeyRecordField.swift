import SwiftUI

/// One dialog's recording. `HotKeyManager` captures and saves; this only starts and ends it.
@MainActor
final class HotKeyRecordState {
    let action: HotKeyAction
    let hotKeys: HotKeyManager
    /// Read under observation: a deletion that finds no binding to clear never ends the recording.
    private let isAvailable: @MainActor () -> Bool

    init(action: HotKeyAction, hotKeys: HotKeyManager, isAvailable: @escaping @MainActor () -> Bool) {
        self.action = action
        self.hotKeys = hotKeys
        self.isAvailable = isAvailable
    }

    /// The settings recorder keeps the current binding in its field; here it stands in for the example.
    var prompt: ShortcutRecorderPopover.State {
        let live = ShortcutRecorderPopover.state(of: hotKeys.capture)
        guard live.isExample, let binding = hotKeys.binding(for: action) else { return live }
        return .binding(binding, label: live.label)
    }

    /// `view` is where a click keeps recording, so a button inside it can still be pressed.
    func begin(in view: NSView?, onEnd: @escaping @MainActor () -> Void) {
        hotKeys.recordingAction = action
        if let view { hotKeys.capture.setActiveRecorderView(view) }
        watch(onEnd)
    }

    func end() {
        if hotKeys.recordingAction == action { hotKeys.recordingAction = nil }
    }

    private func watch(_ onEnd: @escaping @MainActor () -> Void) {
        let isRecording = withObservationTracking {
            hotKeys.recordingAction == action && isAvailable()
        } onChange: { [weak self] in
            Task { @MainActor in self?.watch(onEnd) }
        }
        if !isRecording { onEnd() }
    }
}

struct HotKeyRecordField: View {
    let state: HotKeyRecordState
    @Environment(\.metrics) private var metrics

    var body: some View {
        let prompt = state.prompt
        VStack(spacing: metrics.spacing.md) {
            HStack(spacing: metrics.spacing.sm) {
                ForEach(Array(prompt.caps.enumerated()), id: \.offset) { _, cap in
                    KeyCapChip(text: cap, scale: .hero, prefix: prompt.prefix)
                }
            }
            .frame(height: metrics.size.heroKeyCap)
            .opacity(prompt.isExample ? 0.5 : 1)

            Text(prompt.label)
                .font(metrics.typography.rowTrailing)
                .foregroundStyle(prompt.tint ?? Theme.Colors.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(prompt.label)
        .accessibilityValue(prompt.isExample ? "" : prompt.caps.joined(separator: " "))
        .accessibilityIdentifier("hotkey.recorder")
    }
}
