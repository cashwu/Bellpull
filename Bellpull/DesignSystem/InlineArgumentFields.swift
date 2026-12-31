import SwiftUI

/// One inline field. `id` keys its focus and value, so two fields may share a title.
struct InlineArgument: Equatable {
    let id: String
    let title: String
    /// Non-empty makes the field chosen from the palette's menu rather than typed.
    var options: [String] = []
    /// Never marked as owed: leaving it empty is an answer.
    var isOptional = false

    func optionsMenu(value: Binding<String>) -> PopoverMenuContent? {
        guard !options.isEmpty else { return nil }
        let items = options.map { option in
            PopoverMenuItem(title: option, icon: .blank, isCurrent: value.wrappedValue == option) {
                value.wrappedValue = option
            }
        }
        return PopoverMenuContent(header: title, items: items)
    }
}

struct InlineArgumentFields: View {
    @Environment(\.metrics) private var metrics
    let arguments: [InlineArgument]
    /// The row's glyph, anchoring the strip to it; nil where that row is already listed.
    let symbol: String?
    let tint: IconTint?
    let value: (String) -> Binding<String>
    @FocusState.Binding var focused: String?
    /// A field with options is chosen, not typed, so it hands the palette its menu instead.
    let openOptions: (String) -> Void
    let onSubmit: () -> Void
    /// Fields the caret has left behind. Nothing is owed until one was visited and not answered.
    @State private var visited: Set<String> = []
    /// The caret has been in a typed field since it entered the strip.
    @State private var hasTyped = false
    private var typed: [InlineArgument] { arguments.filter(\.options.isEmpty) }

    /// A choice taking focus never changes the widths: a click on it would lose the chip mid-press.
    private var isUsed: Bool {
        let isChoosing = hasTyped && arguments.contains { $0.id == focused }
        return isChoosing || typed.contains { $0.id == focused }
            || Self.holdsValue(arguments.map(\.id), value: value)
    }

    var body: some View {
        let growingFloor = Self.growingFloor(
            typed.map { Self.fieldWidth(for: $0, metrics: metrics) },
            isUsed: isUsed)
        HStack(spacing: metrics.spacing.xs) {
            if let symbol, let tint {
                IconTile(symbol: symbol, tint: tint, extent: IconCache.appIconBody)
                    .frame(width: Self.height(metrics), height: Self.height(metrics))
            } else if let symbol {
                ResultRowSymbol(name: symbol)
            }
            ForEach(arguments, id: \.id) { argument in
                let isOwed = !argument.isOptional && visited.contains(argument.id)
                if argument.options.isEmpty {
                    ArgumentField(
                        argument: argument, text: value(argument.id), growingFloor: growingFloor,
                        isFocused: focused == argument.id, isOwed: isOwed, onSubmit: onSubmit
                    )
                    .focused($focused, equals: argument.id)
                } else {
                    ArgumentChoiceField(
                        argument: argument, text: value(argument.id),
                        isFocused: focused == argument.id, isOwed: isOwed,
                        onOpen: { openOptions(argument.id) }, onSubmit: onSubmit
                    )
                    .focused($focused, equals: argument.id)
                }
            }
        }
        .onChange(of: focused, initial: true) {
            if focused == nil {
                hasTyped = false
            } else if typed.contains(where: { $0.id == focused }) {
                hasTyped = true
            }
        }
        // Only a field the caret has been in and left may say it is still owed a value.
        .onChange(of: focused) { previous, _ in
            if let previous, arguments.contains(where: { $0.id == previous }) {
                visited.insert(previous)
            }
        }
    }

    static func height(_ metrics: InterfaceMetrics) -> CGFloat { metrics.size.resultRowIcon }

    static func holdsValue(_ fields: [String], value: (String) -> Binding<String>) -> Bool {
        fields.contains { !value($0).wrappedValue.isEmpty }
    }

    /// Nil until the strip is used, so moving the selection past a row never flashes a wide field.
    /// One floor for every growing field, so a long name cannot take more than an equal share.
    static func growingFloor(_ compactWidths: [CGFloat], isUsed: Bool) -> CGFloat? {
        guard isUsed, !compactWidths.isEmpty else { return nil }
        return compactWidths.reduce(0, +) / CGFloat(compactWidths.count)
    }

    /// The compact strip: what the search field must leave free, however wide the fields grow.
    static func totalWidth(
        for arguments: [InlineArgument], hasIcon: Bool, metrics: InterfaceMetrics
    ) -> CGFloat {
        let fields = arguments.reduce(0) {
            $0 + fieldWidth(for: $1, metrics: metrics) + metrics.spacing.sm * 2
        }
        let gaps = CGFloat(arguments.count + (hasIcon ? 0 : -1)) * metrics.spacing.xs
        return fields + gaps + (hasIcon ? height(metrics) : 0)
    }

    static func fieldWidth(for argument: InlineArgument, metrics: InterfaceMetrics) -> CGFloat {
        let title = CGFloat(argument.title.count) * metrics.scaled(7)
        return min(max(title + metrics.scaled(34), metrics.scaled(72)), metrics.scaled(160))
    }
}

/// Shared chrome, so a typed field and a chosen one read as the same control.
private struct ArgumentFieldChrome: ViewModifier {
    @Environment(\.metrics) private var metrics
    let argument: InlineArgument
    /// Set while the field grows into an equal share of the row; nil keeps it compact.
    var growingFloor: CGFloat?
    let isFocused: Bool
    /// Visited, left, and still empty — the only state that earns a warning edge.
    let isOwed: Bool
    @Binding var hovered: Bool

    func body(content: Content) -> some View {
        let width = InlineArgumentFields.fieldWidth(for: argument, metrics: metrics)
        content
            .frame(minWidth: growingFloor ?? width, maxWidth: growingFloor == nil ? width : .infinity)
            .padding(.horizontal, metrics.spacing.sm)
            .frame(height: InlineArgumentFields.height(metrics))
            .background(
                RoundedRectangle(cornerRadius: metrics.radius.row, style: .continuous).fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: metrics.radius.row, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
            .onHover { hovered = $0 }
            .help(help)
    }

    private var help: String {
        if isOwed { return String(localized: "\(argument.title) — required") }
        return argument.isOptional ? String(localized: "\(argument.title) — optional") : argument.title
    }

    private var fill: Color {
        if isFocused { return Theme.Colors.selection }
        if hovered { return Theme.Colors.rowHover }
        return Theme.Colors.cardFill
    }

    /// Focus reads as a brighter edge; only a field left behind unanswered turns red.
    private var stroke: Color {
        if isFocused { return Color.accentColor }
        if isOwed { return Theme.Colors.destructive.opacity(0.55) }
        return Theme.Colors.cardStroke
    }
}

private struct ArgumentField: View {

    @Environment(\.metrics) private var metrics
    let argument: InlineArgument
    @Binding var text: String
    let growingFloor: CGFloat?
    let isFocused: Bool
    let isOwed: Bool
    let onSubmit: () -> Void
    @State private var hovered = false

    var body: some View {
        field
            .accessibilityLabel(Text(verbatim: argument.title))
            .textFieldStyle(.plain)
            .font(metrics.typography.rowTrailing)
            .tint(Theme.Colors.textPrimary)
            .clipped()
            .pointerStyle(.horizontalText)
            .onSubmit(onSubmit)
            .modifier(
                ArgumentFieldChrome(
                    argument: argument, growingFloor: growingFloor, isFocused: isFocused,
                    isOwed: isOwed && text.isEmpty, hovered: $hovered))
    }
    @ViewBuilder
    private var field: some View {
        let prompt = Text(argument.title).foregroundStyle(Theme.Colors.textTertiary)
        TextField(text: $text, prompt: prompt) { Text(argument.title) }
    }
}

/// A field with options: the value is picked from the palette's own menu, never typed.
private struct ArgumentChoiceField: View {
    @Environment(\.metrics) private var metrics
    let argument: InlineArgument
    @Binding var text: String
    let isFocused: Bool
    let isOwed: Bool
    let onOpen: () -> Void
    let onSubmit: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: metrics.spacing.xxs) {
            Text(text.isEmpty ? argument.title : text)
                .font(metrics.typography.rowTrailing)
                .foregroundStyle(
                    text.isEmpty ? Theme.Colors.textTertiary : Theme.Colors.textPrimary
                )
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(Theme.Colors.textTertiary)
        }
        .modifier(
            ArgumentFieldChrome(
                argument: argument, isFocused: isFocused, isOwed: isOwed && text.isEmpty,
                hovered: $hovered)
        )
        .contentShape(Rectangle())
        .focusable()
        // The chrome draws the focused edge, so AppKit's blue ring would be a second one.
        .focusEffectDisabled()
        .onTapGesture(perform: onOpen)
        .onKeyPress(keys: [.return, .space, KeyEquivalent("\u{3}")], phases: .down) { press in
            if press.key == .space || text.isEmpty {
                onOpen()
            } else {
                onSubmit()
            }
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(argument.title))
        .accessibilityValue(Text(text.isEmpty ? String(localized: "No value") : text))
        .accessibilityHint(Text("Opens a list of choices"))
        .accessibilityAddTraits(.isButton)
    }
}
