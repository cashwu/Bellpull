import SwiftUI

/// Choose a note for a chat: the field searches titles and text, ↵ attaches the selected one.
struct NotePickerScreen: PaletteScreen {
    let session: NotePickerSession
    let vm: PaletteState
    let attach: (NoteID) -> Void

    var rows: [NoteSummary] { session.notes }

    var primaryActionTitle: String { PopoverMenuItem.attachToChatTitle }

    /// The footer already names the only action there is.
    func hasActions(at selection: Int) -> Bool { false }

    func activate(at selection: Int) {
        let rows = rows
        guard session.isCurrent(for: vm.query), rows.indices.contains(selection) else { return }
        attach(rows[selection].id)
    }

    func secondary(at selection: Int) -> Bool { false }

    /// ⇥ would otherwise leave for the launcher and end the pick.
    func tab(at selection: Int, backwards: Bool) -> Bool { true }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(content(selection: selection, scroll: scroll))
    }

    @ViewBuilder
    private func content(selection: Int, scroll: ScrollIntent) -> some View {
        let rows = rows
        if let failure = session.failure {
            EmptyResults(
                text: String(localized: "Can’t read your notes"), detail: failure.errorDescription,
                systemImage: "exclamationmark.triangle")
        } else if !session.isLoaded {
            Color.clear
        } else if rows.isEmpty {
            EmptyResults(
                text: String(localized: "No notes found"), systemImage: PaletteMode.notePicker.systemImage)
        } else {
            NotePickerList(
                rows: rows, selectedID: rows.indices.contains(selection) ? rows[selection].id : nil,
                scroll: scroll,
                onSelect: { vm.selection = $0 },
                onActivate: { activate(at: vm.selection) })
        }
    }
}

private struct NotePickerList: View {
    @Environment(\.metrics) private var metrics
    let rows: [NoteSummary]
    let selectedID: NoteID?
    let scroll: ScrollIntent
    let onSelect: (Int) -> Void
    let onActivate: () -> Void

    private var firstRowSelected: Bool { selectedID != nil && selectedID == rows.first?.id }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id.rawValue) { index, note in
                        NotePickerRow(note: note, selected: note.id == selectedID)
                            .selectionFrame(note.id == selectedID)
                            .contentShape(Rectangle())
                            .onTapGesture { onSelect(index) }
                            .simultaneousGesture(
                                TapGesture(count: 2).onEnded {
                                    onSelect(index)
                                    onActivate()
                                }
                            )
                    }
                }
                .padding(.horizontal, metrics.spacing.md)
                .padding(.vertical, metrics.spacing.md)
                .hideNativeScrollers()
                .scrollOriginAnchor()
            }
            .edgeDissolve()
            .thinScrollbar()
            .scrollFollowsSelection(
                scroll, row: selectedID?.rawValue, atOrigin: firstRowSelected, proxy: proxy)
        }
    }
}

private struct NotePickerRow: View {
    @Environment(\.metrics) private var metrics
    let note: NoteSummary
    let selected: Bool
    @State private var hovered = false

    private var fill: Color {
        if selected { return Theme.Colors.selection }
        if hovered { return Theme.Colors.rowHover }
        return .clear
    }

    var body: some View {
        HStack(spacing: metrics.spacing.lg) {
            ResultRowSymbol(name: "text.page")
            Text(note.displayTitle)
                .font(metrics.typography.rowTitle)
                .lineLimit(1)
            Spacer(minLength: metrics.spacing.md)
            Text(note.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                .font(metrics.typography.rowTrailing)
                .foregroundStyle(Theme.Colors.textTertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, metrics.spacing.md)
        .padding(.vertical, metrics.spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: metrics.radius.row, style: .continuous).fill(fill)
        )
        .armedHover($hovered)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
