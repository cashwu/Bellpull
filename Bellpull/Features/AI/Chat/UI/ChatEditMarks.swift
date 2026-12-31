import AppKit
import SwiftUI

/// Beside Copy under every question; the question goes back to the composer.
struct ChatEditButton: View {
    @Environment(\.metrics) private var metrics
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "pencil")
                .font(metrics.typography.keyCap)
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: metrics.size.chatMessageAction, height: metrics.size.chatMessageAction)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Edit Message")
        .accessibilityLabel("Edit Message")
    }
}

/// Over the window composer's text, which is a sent question rather than a new one.
struct ChatEditBanner: View {
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Label("Editing Message", systemImage: "pencil")
                .foregroundStyle(.secondary)
            Text("Sending replaces everything after it.")
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button(action: onCancel) {
                Image(systemName: "xmark").foregroundStyle(.secondary).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Cancel Editing")
            .accessibilityLabel("Cancel Editing")
        }
        .font(.callout)
        .padding(.horizontal, Theme.Spacing.sm)
    }
}

/// Quick AI's banner, in the header beside the field; a click cancels.
struct ChatEditPill: View {
    @Environment(\.metrics) private var metrics
    let onCancel: () -> Void

    private static let title = String(localized: "Editing Message")

    /// Load-bearing: part of the strip width that `searchFieldWidth(for:)` takes out of the field.
    static func width(_ metrics: InterfaceMetrics) -> CGFloat {
        metrics.size.chatAttachmentGlyph + metrics.spacing.xs + titleWidth(metrics)
            + metrics.spacing.sm * 2
    }

    private static func titleWidth(_ metrics: InterfaceMetrics) -> CGFloat {
        (title as NSString).size(withAttributes: [.font: metrics.typography.chipNSFont])
            .width.rounded(.up)
    }

    var body: some View {
        Button(action: onCancel) {
            HStack(spacing: metrics.spacing.xs) {
                Image(systemName: "pencil").frame(width: metrics.size.chatAttachmentGlyph)
                Text(verbatim: Self.title)
                    .lineLimit(1)
                    .frame(width: Self.titleWidth(metrics), alignment: .leading)
            }
            .font(metrics.typography.chip)
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, metrics.spacing.sm)
            .padding(.vertical, metrics.spacing.xxs)
            .background(Capsule().fill(Theme.Colors.controlSurface))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Cancel Editing")
        .accessibilityLabel(Self.title)
        .accessibilityHint("Cancel Editing")
    }
}
