import SwiftUI

/// The inline argument fields beside the search field; their own `FocusState`, Tab hands over.
struct RaycastCommandArgumentsRow: View {
    @Environment(\.metrics) private var metrics
    let arguments: [RaycastExtensionCommandArgument]
    /// The selected command's glyph, drawn as a leading chip so the fields read as belonging to it.
    let icon: EntryIcon
    /// Binding factory keyed by argument name — the values live in the palette view's state.
    let value: (String) -> Binding<String>
    @FocusState.Binding var focused: String?
    let onSubmit: () -> Void

    var body: some View {
        HStack(spacing: metrics.spacing.xs) {
            EntryIconView(source: icon)
                .frame(width: Self.height(metrics), height: Self.height(metrics))
            ForEach(arguments, id: \.name) { argument in
                ArgumentField(
                    argument: argument,
                    text: value(argument.name),
                    isFocused: focused == argument.name,
                    onSubmit: onSubmit
                )
                .focused($focused, equals: argument.name)
            }
        }
    }

    static func height(_ metrics: InterfaceMetrics) -> CGFloat { metrics.scaled(26) }

    /// The header shrinks the search field to exactly the room left over.
    static func totalWidth(for arguments: [RaycastExtensionCommandArgument], metrics: InterfaceMetrics) -> CGFloat {
        let fields = arguments.reduce(0) { $0 + fieldWidth(for: $1, metrics: metrics) }
        return fields + CGFloat(arguments.count) * metrics.spacing.xs + height(metrics)
    }

    static func fieldWidth(
        for argument: RaycastExtensionCommandArgument, metrics: InterfaceMetrics
    )
        -> CGFloat
    {
        let placeholder = CGFloat(argument.placeholder.count) * metrics.scaled(7)
        return min(max(placeholder + metrics.scaled(20), metrics.scaled(62)), metrics.scaled(150))
    }
}

private struct ArgumentField: View {
    private var form: RaycastExtensionFormMetrics { RaycastExtensionFormMetrics(scale: metrics.scale) }
    @Environment(\.metrics) private var metrics
    let argument: RaycastExtensionCommandArgument
    @Binding var text: String
    let isFocused: Bool
    let onSubmit: () -> Void

    var body: some View {
        TextField(
            "", text: $text,
            prompt: Text(argument.placeholder).foregroundStyle(Theme.Colors.textTertiary)
        )
        .textFieldStyle(.plain)
        .font(metrics.typography.rowTrailing)
        .tint(.white)
        .onSubmit(onSubmit)
        // Sized to the placeholder so a three-argument command still fits.
        .frame(width: RaycastCommandArgumentsRow.fieldWidth(for: argument, metrics: metrics))
        .padding(.horizontal, metrics.spacing.sm)
        .frame(height: RaycastCommandArgumentsRow.height(metrics))
        .background(
            RoundedRectangle(cornerRadius: form.controlCornerRadius, style: .continuous)
                .fill(RaycastExtensionColors.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: form.controlCornerRadius, style: .continuous)
                .strokeBorder(
                    stroke, lineWidth: isFocused ? form.focusStrokeWidth : Theme.Size.hairline)
        )
        .help(
            argument.required
                ? String(localized: "\(argument.placeholder) — required") : argument.placeholder)
    }

    private var stroke: Color {
        if isFocused { return RaycastExtensionColors.fieldStroke }
        if argument.required && text.isEmpty { return Color.orange.opacity(0.45) }
        return RaycastExtensionColors.fieldStroke
    }
}
