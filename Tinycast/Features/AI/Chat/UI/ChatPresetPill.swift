import AppKit
import SwiftUI

/// Names the preset Quick AI's chat runs on, which nothing else on that screen shows.
struct ChatPresetPill: View {
    @Environment(\.metrics) private var metrics
    let stamp: ChatPreset.Stamp

    /// Load-bearing: part of the strip width that `searchFieldWidth(for:)` takes out of the field.
    static func width(for stamp: ChatPreset.Stamp, _ metrics: InterfaceMetrics) -> CGFloat {
        metrics.size.chatAttachmentGlyph + metrics.spacing.xs + nameWidth(of: stamp, metrics)
            + metrics.spacing.sm * 2
    }

    private static func nameWidth(of stamp: ChatPreset.Stamp, _ metrics: InterfaceMetrics) -> CGFloat {
        let text = (stamp.name as NSString).size(
            withAttributes: [.font: metrics.typography.chipNSFont])
        return min(text.width.rounded(.up), metrics.scaled(Theme.Size.chatPresetName))
    }

    var body: some View {
        let nameWidth = Self.nameWidth(of: stamp, metrics)
        HStack(spacing: metrics.spacing.xs) {
            Image(systemName: stamp.symbol)
                .symbolRenderingMode(.hierarchical)
                .frame(width: metrics.size.chatAttachmentGlyph)
            // Gives way in a crowded header, where a fixed width would push the model button out.
            Text(verbatim: stamp.name)
                .lineLimit(1)
                .frame(minWidth: 0, idealWidth: nameWidth, maxWidth: nameWidth, alignment: .leading)
        }
        .font(metrics.typography.chip)
        .foregroundStyle(Theme.Colors.textSecondary)
        .padding(.horizontal, metrics.spacing.sm)
        .padding(.vertical, metrics.spacing.xxs)
        .background(Capsule().fill(Theme.Colors.controlSurface))
        .help(stamp.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stamp.name)
        .accessibilityHint("This chat's preset")
    }
}
