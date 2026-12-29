import SwiftUI

struct EventEditorView: View {
    @Bindable var editor: EventEditorSession
    let openMenuCorner: MenuPanelCorner?
    let openInputMenu: (PopoverMenuContent, MenuPanelCorner, Int) -> Void
    let onClose: () -> Void

    @Environment(CalendarStore.self) private var store
    @Environment(PaletteState.self) private var palette
    @Environment(\.metrics) private var metrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focusedField: EventEditorSession.Field?
    @FocusState private var focusedControl: EventEditorSession.Field?
    @State private var menuFrames: [EventEditorSession.Field: CGRect] = [:]

    var body: some View {
        ScrollViewReader { proxy in
            form.onChange(of: editor.focusedField) { _, field in
                // A click already has the field under the pointer; only a keyboard move scrolls.
                guard focusedField != field else { return }
                focusedField = field
                proxy.scrollTo(field, anchor: .center)
            }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: metrics.spacing.xxl) {
                FormRow("Title") {
                    textField(
                        $editor.draft.title, field: .title, placeholder: String(localized: "Event title"),
                        label: String(localized: "Event title"))
                }
                timing
                FormRow { allDayToggle }
                FormRow("Calendar") { calendarMenu }
                FormRow("Location") {
                    textField(
                        $editor.draft.location, field: .location, placeholder: String(localized: "Optional"),
                        label: String(localized: "Location"))
                }
                FormRow("Web Address", alignment: .top) {
                    VStack(alignment: .leading, spacing: metrics.spacing.md) {
                        textField(
                            $editor.draft.link, field: .link, placeholder: String(localized: "Optional"),
                            label: String(localized: "Web Address"))
                        if editor.draft.hasInvalidLink {
                            problem(Text("This isn't a valid web address."))
                        }
                    }
                }
                FormRow(LocalizedStringResource("event-notes", defaultValue: "Notes"), alignment: .top) {
                    FormTextArea(
                        text: $editor.draft.notes, selection: .constant(nil), focused: focus(.notes),
                        minimumHeight: metrics.size.textAreaUnit * 2,
                        label: String(localized: "event-notes", defaultValue: "Notes"),
                        moveFocus: editor.advanceFocus
                    )
                    .formFieldChrome(focused: focusedField == .notes)
                    .id(EventEditorSession.Field.notes)
                }
            }
            .font(metrics.typography.rowTitle)
            .foregroundStyle(Theme.Colors.textPrimary)
            .padding(.horizontal, metrics.spacing.xxxl * 2)
            .padding(.vertical, metrics.spacing.md)
        }
        .scrollClipDisabled()
        .edgeDissolve()
        .focusEffectDisabled()
        .task(id: palette.focusToken) {
            palette.noteEditingField(true)
            await Task.yield()
            guard !Task.isCancelled else { return }
            focusedField = editor.focusedField
        }
        .onChange(of: focusedField) { _, field in
            if let field { editor.focusedField = field }
            // Never cleared for an AppKit field: SwiftUI would resign the one that just took focus.
            if let field, !Self.appKitFields.contains(field) { focusedControl = field }
        }
        .onChange(of: focusedControl) { _, field in
            if let field { focusedField = field }
        }
        .onDisappear {
            onClose()
            palette.noteEditingField(false)
        }
    }

    /// These take first responder themselves rather than through SwiftUI's focus.
    private static let appKitFields: Set<EventEditorSession.Field> = [
        .title, .startDate, .firstDay, .lastDay, .location, .link, .notes
    ]

    private func focus(_ field: EventEditorSession.Field) -> Binding<Bool> {
        Binding(
            get: { focusedField == field },
            set: { value in
                if value { focusedField = field } else if focusedField == field { focusedField = nil }
            })
    }

    @ViewBuilder
    private var timing: some View {
        if let days = editor.draft.allDay {
            FormRow("Start Date") {
                dateField(
                    String(localized: "Start Date"), field: .firstDay, elements: .yearMonthDay,
                    selection: Binding(
                        get: { days.first },
                        set: { editor.draft.allDay?.moveFirst(to: $0, calendar: .current) }))
            }
            FormRow("End Date", alignment: .top) {
                VStack(alignment: .leading, spacing: metrics.spacing.md) {
                    dateField(
                        String(localized: "End Date"), field: .lastDay, elements: .yearMonthDay,
                        selection: Binding(
                            get: { days.last }, set: { editor.draft.allDay?.last = Calendar.current.startOfDay(for: $0) }))
                    if !days.isValid { problem(Text("The end date is before the start date.")) }
                }
            }
        } else {
            FormRow("Start") { startMenu }
            if let start = editor.draft.chosenStart {
                FormRow {
                    dateField(
                        String(localized: "Date & Time"), field: .startDate,
                        elements: [.yearMonthDay, .hourMinute],
                        selection: Binding(get: { start }, set: { editor.draft.chosenStart = $0 }))
                }
            }
            FormRow("Duration") {
                menu(
                    String(localized: "Duration"), field: .duration,
                    value: EventDraft.label(duration: editor.draft.durationMinutes, locale: .current),
                    selected: EventDraft.durations.firstIndex(of: editor.draft.durationMinutes) ?? 0
                ) {
                    EventDraft.durations.map { minutes in
                        PopoverMenuItem(
                            title: EventDraft.label(duration: minutes, locale: .current), icon: .blank
                        ) { editor.draft.durationMinutes = minutes }
                    }
                }
            }
        }
    }

    private var startMenu: some View {
        let isChosen = editor.draft.chosenStart != nil
        let offsets = EventDraft.startOffsets
        return menu(
            String(localized: "Start"), field: .start,
            value: isChosen
                ? String(localized: "Date & Time")
                : EventDraft.label(startOffset: editor.draft.startOffsetMinutes, locale: .current),
            selected: isChosen
                ? offsets.count : offsets.firstIndex(of: editor.draft.startOffsetMinutes) ?? 0
        ) {
            offsets.map { minutes in
                PopoverMenuItem(
                    title: EventDraft.label(startOffset: minutes, locale: .current), icon: .blank
                ) { editor.chooseOffset(minutes) }
            } + [
                PopoverMenuItem(
                    title: String(localized: "Choose Date & Time…"), icon: .blank, startsSection: true
                ) { editor.chooseDateAndTime(now: Date(), calendar: .current) }
            ]
        }
    }

    private var allDayToggle: some View {
        let isOn = Binding(
            get: { editor.draft.allDay != nil },
            set: {
                focusedField = .allDay
                editor.setAllDay($0, now: Date(), calendar: .current)
            })
        return Toggle("All-day", isOn: isOn)
            .toggleStyle(.checkbox)
            .focusable()
            .focused($focusedControl, equals: .allDay)
            .onKeyPress(.space) {
                isOn.wrappedValue.toggle()
                return .handled
            }
            .padding(.horizontal, metrics.spacing.sm)
            .frame(height: metrics.size.dialogButtonHeight)
            .overlay {
                if focusedField == .allDay {
                    RoundedRectangle(cornerRadius: metrics.radius.formField)
                        .strokeBorder(Theme.Colors.border, lineWidth: metrics.size.formFieldFocusStroke)
                        .allowsHitTesting(false)
                }
            }
            .id(EventEditorSession.Field.allDay)
    }

    private var calendarMenu: some View {
        let calendars = store.eventCalendars.writable
        let chosen = store.eventCalendar(for: editor.draft)
        return menu(
            String(localized: "Calendar"), field: .calendar,
            value: chosen?.title ?? String(localized: "No calendar on this Mac accepts new events."),
            detail: chosen?.accountName, color: chosen?.color,
            selected: calendars.firstIndex { $0.id == chosen?.id } ?? 0
        ) {
            calendars.enumerated().map { index, calendar in
                let startsAccount = index == 0 || calendars[index - 1].accountID != calendar.accountID
                return PopoverMenuItem(
                    title: calendar.title,
                    icon: .custom { _ in AnyView(ColorDot(color: calendar.color?.color ?? .clear)) },
                    sectionTitle: startsAccount ? calendar.accountName : nil,
                    startsSection: startsAccount && index > 0
                ) { editor.draft.calendarID = calendar.id }
            }
        }
    }

    private func textField(
        _ text: Binding<String>, field: EventEditorSession.Field, placeholder: String, label: String
    ) -> some View {
        FormTextInput(
            text: text, focused: focus(field), placeholder: placeholder, label: label,
            moveFocus: editor.advanceFocus
        )
        .frame(height: metrics.size.dialogButtonHeight)
        .formFieldChrome(focused: focusedField == field)
        .id(field)
    }

    private func dateField(
        _ label: String, field: EventEditorSession.Field, elements: NSDatePicker.ElementFlags,
        selection: Binding<Date>
    ) -> some View {
        ExtensionFormDateInput(
            selection: selection, focused: focus(field), label: label, elements: elements,
            calendar: .current, moveFocus: editor.advanceFocus
        )
        .padding(.horizontal, metrics.spacing.xl)
        .frame(height: metrics.size.dialogButtonHeight)
        .formFieldChrome(focused: focusedField == field)
        .id(field)
    }

    private func problem(_ text: Text) -> some View {
        text.font(metrics.typography.rowTrailing)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func menu(
        _ title: String, field: EventEditorSession.Field, value: String, detail: String? = nil,
        color: MeetingEvent.CalendarColor? = nil, selected: Int,
        items: @escaping () -> [PopoverMenuItem]
    ) -> some View {
        let frame = menuFrames[field] ?? .zero
        let isOpen = openMenuCorner == .belowControl(frame)
        let open = {
            let items = items()
            guard !items.isEmpty else { return }
            focusedField = field
            openInputMenu(PopoverMenuContent(items: items), .belowControl(frame), selected)
        }
        return HStack {
            if let color { ColorDot(color: color.color) }
            Text(value).lineLimit(1)
            Spacer()
            if let detail {
                Text(detail).lineLimit(1)
                    .font(metrics.typography.rowTrailing)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Image(systemName: "chevron.down")
                .font(metrics.typography.disclosure)
                .foregroundStyle(Theme.Colors.textSecondary)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .animation(reduceMotion ? nil : Theme.MenuMotion.chevronAnimation, value: isOpen)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, metrics.spacing.xl)
        .frame(height: metrics.size.dialogButtonHeight)
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .focusable()
        .focused($focusedControl, equals: field)
        .onKeyPress(keys: [.return, .space, .downArrow]) { _ in
            open()
            return .handled
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            menuFrames[field] = $0
        }
        .formFieldChrome(focused: focusedField == field)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue([value, detail].compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .id(field)
    }
}
