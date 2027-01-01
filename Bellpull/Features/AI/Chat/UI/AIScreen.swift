import SwiftUI

/// Quick AI: one palette screen whose search field is the composer.
struct AIScreen: PaletteScreen {
    let vm: PaletteState
    let metrics: InterfaceMetrics
    let chat: AIChatState
    let coordinator: QuickAICoordinator
    let chatCoordinator: AIChatCoordinator
    /// The staged files' menu is the palette's to hang, like every other header menu.
    let openAttachments: () -> Void

    struct Row: Identifiable {
        let id = "ai-chat"
    }

    let rows = [Row()]

    private var returnAction: AIChatState.ReturnAction {
        chat.returnAction(for: vm.query, defaultAction: coordinator.defaultAction)
    }

    var primaryActionTitle: String {
        switch returnAction {
        case .stop: String(localized: "Stop")
        case .perform(.paste): vm.pasteTarget?.pasteTitle ?? String(localized: "Paste")
        case .perform(let action): action.title
        case .send: String(localized: "Send")
        }
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        let onReturn = returnAction
        var items: [PopoverMenuItem] = []
        if chat.isStreaming {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Stop Response"), systemImage: "stop.fill", shortcut: "⌘."
                ) {
                    coordinator.stopResponse()
                })
        }
        items.append(
            PopoverMenuItem(
                title: chat.session.messages.isEmpty
                    ? String(localized: "Open AI Chat") : String(localized: "Continue in AI Chat"),
                systemImage: "bubble.left.and.bubble.right",
                shortcut: onReturn.keycap(of: .continueInChat)
            ) {
                coordinator.continueInChat()
            })
        items.append(
            PopoverMenuItem(
                title: String(localized: "New Chat"), systemImage: "plus.bubble", shortcut: "⌘N"
            ) {
                coordinator.startNewChat()
            })
        items.append(ChatAttachMenu.item(coordinator: coordinator))
        if canRegenerate {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Regenerate Response"), systemImage: "arrow.clockwise",
                    shortcut: "⌘R"
                ) {
                    coordinator.regenerate()
                })
        }
        if chat.canEditLastQuestion {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Edit Last Message"), systemImage: "pencil",
                    shortcut: "⌘E"
                ) {
                    coordinator.editMessage()
                })
        }
        let pastes = chat.pastableResponse != nil
        if pastes {
            items.append(
                PopoverMenuItem(
                    title: vm.pasteTarget.map { String(localized: "Paste Last Response to \($0.name)") }
                        ?? String(localized: "Paste Last Response"),
                    icon: .paste(vm.pasteTarget, fallback: "doc.on.clipboard"), startsSection: true,
                    shortcut: onReturn.keycap(of: .paste)
                ) {
                    coordinator.pasteLastResponse()
                })
        }
        if chat.lastAssistantText != nil {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Copy Last Response"), systemImage: "doc.on.doc",
                    startsSection: !pastes,
                    shortcut: onReturn.keycap(of: .copy)
                ) {
                    // The row that shows ↵ does what ↵ does, which closes the palette too.
                    if onReturn == .perform(.copy) {
                        coordinator.perform(.copy)
                    } else {
                        coordinator.copyLastResponse()
                    }
                })
        }
        if !chat.pendingAttachments.isEmpty {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Remove Attachments"), systemImage: "paperclip",
                    startsSection: chat.lastAssistantText == nil
                ) {
                    coordinator.clearAttachments()
                })
        }
        items.append(
            PopoverMenuItem(
                title: String(localized: "Chat History"), systemImage: "clock.arrow.circlepath",
                startsSection: true,
                shortcut: "⌘Y"
            ) {
                coordinator.showHistory()
            })
        items.append(
            PopoverMenuItem(
                title: String(localized: "AI Settings"), systemImage: "slider.horizontal.3",
                shortcut: "⌥⌘,"
            ) {
                chatCoordinator.showSettings()
            })
        return PopoverMenuContent(header: chatCoordinator.title(of: chat), items: items)
    }

    func activate(at selection: Int) {
        let setAside = chat.edit?.draft ?? ""
        switch returnAction {
        case .stop: coordinator.stopResponse()
        case .perform(let action): coordinator.perform(action)
        case .send: if coordinator.send(vm.query) { vm.query = setAside }
        }
    }

    func secondary(at selection: Int) -> Bool { coordinator.pasteLastResponse() }

    /// There is one row, so ↑ over an empty field has nothing else to mean.
    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        if axis == .vertical, delta < 0, vm.query.isEmpty { coordinator.editMessage() }
        return nil
    }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        switch shortcut {
        case .continueInChat: coordinator.continueInChat()
        case .newItem: coordinator.startNewChat()
        case .restart where canRegenerate: coordinator.regenerate()
        case .edit where chat.canEditLastQuestion: coordinator.editMessage()
        case .copyFile where chat.lastAssistantText != nil: coordinator.copyLastResponse()
        case .quickLook: coordinator.showHistory()
        case .pin where chat.isStreaming: coordinator.stopResponse()
        case .settings: chatCoordinator.showSettings()
        default: return false
        }
        return true
    }

    func actionSubmenu(for shortcut: PaletteShortcut, at selection: Int) -> String? {
        shortcut == .attach ? ChatAttachMenu.id : nil
    }

    private var canRegenerate: Bool { chat.canRegenerate }

    func headerAccessory(
        at selection: Int, focus: FocusState<String?>.Binding
    ) -> PaletteHeaderAccessory? {
        let attachments = chat.pendingAttachments
        let addressed = chatCoordinator.addressedServer(in: vm.query)
        let preset = chatCoordinator.offersPresets(for: chat) ? chat.session.preset : nil
        let widths: [CGFloat] = [
            chat.edit.map { _ in ChatEditPill.width(metrics) },
            preset.map { ChatPresetPill.width(for: $0, metrics) },
            addressed.map { _ in ComposerChip.width(metrics) },
            attachments.isEmpty ? nil : AttachmentsPill.width(for: attachments, metrics)
        ].compactMap(\.self)
        guard !widths.isEmpty else { return nil }
        return PaletteHeaderAccessory(
            width: widths.reduce(metrics.spacing.md, +) + CGFloat(widths.count - 1) * metrics.spacing.sm,
            fieldNames: [], firstIncompleteField: nil,
            view: AnyView(
                HStack(spacing: metrics.spacing.sm) {
                    if chat.edit != nil { ChatEditPill { coordinator.cancelEditing() } }
                    if let preset { ChatPresetPill(stamp: preset) }
                    if let addressed {
                        ComposerChip(symbol: "wrench.and.screwdriver", label: "@\(addressed.slug)")
                    }
                    // Absent, not empty: an empty stack would still take a gap after the `@` chip.
                    if !attachments.isEmpty {
                        AttachmentsPill(attachments: attachments, onOpen: openAttachments)
                    }
                }
                // Clear of the caret, so a chip never reads as laid over the last word.
                .padding(.leading, metrics.spacing.md)))
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(
            AIChatView(
                chat: chat,
                settings: chatCoordinator.aiSettings,
                availability: { chatCoordinator.availability(for: chat) },
                onConfigure: chatCoordinator.showSettings,
                onAppear: chatCoordinator.prepareForChat,
                onChoose: { coordinator.send($0) },
                onEdit: { coordinator.editMessage($0) }))
    }
}

private struct AIChatView: View {
    let chat: AIChatState
    let settings: AISettingsStore
    let availability: () -> String?
    let onConfigure: () -> Void
    let onAppear: () -> Void
    let onChoose: (String) -> Void
    let onEdit: (UUID) -> Void

    var body: some View {
        Group {
            if chat.session.messages.isEmpty {
                // Read in the body, so a CLI signing in or a provider switched on is seen at once.
                let unavailability = availability()
                AIEmptyState(
                    message: chat.notice ?? unavailability,
                    canConfigure: chat.notice != nil || unavailability != nil,
                    onConfigure: onConfigure)
            } else {
                ChatTranscriptView(
                    messages: chat.session.messages,
                    status: chat.liveStatus,
                    usage: chat.usage,
                    surface: .palette,
                    onEdit: chat.canEditMessages ? onEdit : nil,
                    editingID: chat.edit?.messageID,
                    onChoose: chat.isStreaming || chat.edit != nil || !settings.choicesEnabled
                        ? nil : onChoose
                )
                .environment(\.chatExpandsReasoning, settings.expandsReasoning)
            }
        }
        .onAppear(perform: onAppear)
    }
}

private struct AttachmentsPill: View {
    @Environment(\.metrics) private var metrics
    let attachments: [ChatAttachment]
    let onOpen: () -> Void

    private static func others(_ attachments: [ChatAttachment]) -> String? {
        attachments.count > 1 ? "+\(attachments.count - 1)" : nil
    }

    /// Load-bearing: part of the strip width that `searchFieldWidth(for:)` takes out of the field.
    static func width(for attachments: [ChatAttachment], _ metrics: InterfaceMetrics) -> CGFloat {
        let pill = metrics.size.chatAttachmentInset * 2 + metrics.size.chatAttachmentThumb
        guard let others = others(attachments) else { return pill }
        let text = (others as NSString).size(
            withAttributes: [.font: metrics.typography.chipNSFont]
        ).width
        return pill + metrics.spacing.xs + text + metrics.spacing.xs
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: metrics.spacing.xs) {
                if let newest = attachments.last { AttachmentGlyph(attachment: newest) }
                if let others = Self.others(attachments) {
                    Text(others)
                        .font(metrics.typography.chip)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.trailing, metrics.spacing.xs)
                }
            }
            .padding(metrics.size.chatAttachmentInset)
            .background(
                RoundedRectangle(cornerRadius: metrics.radius.attachmentChip, style: .continuous)
                    .fill(Theme.Colors.controlSurface)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(attachments.map(\.name).joined(separator: "\n"))
        .accessibilityLabel(
            attachments.count == 1
                ? "Attached \(attachments[0].name)" : "\(attachments.count) files attached")
    }
}

/// The newest file's kind as a glyph; its picture waits in the menu, where a row has the room.
private struct AttachmentGlyph: View {
    @Environment(\.metrics) private var metrics
    let attachment: ChatAttachment

    var body: some View {
        Image(systemName: attachment.glyph)
            .font(metrics.typography.chip)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(Theme.Colors.textSecondary)
            .frame(width: metrics.size.chatAttachmentThumb, height: metrics.size.chatAttachmentThumb)
    }
}

extension ChatAttachment {
    var glyph: String {
        switch kind {
        case .image: return "photo"
        case .pdf: return "doc.richtext"
        case .text: return document?.textGlyph ?? "doc.plaintext"
        }
    }

    var menuIcon: PopoverMenuIcon {
        guard case .image = kind, let preview else { return .symbol(glyph) }
        return .thumbnail(id: id, data: preview)
    }
}

extension AIDocument {
    /// What an inlined document shows beside its name: a web page, selection or copy is not a file.
    var textGlyph: String {
        if isWebPage { return "safari" }
        if isClipboardText { return PaletteMode.clipboard.systemImage }
        return isSelectedText ? "text.quote" : "doc.plaintext"
    }
}

struct AIModelButton: View {
    let title: String
    let icon: PopoverMenuIcon
    let isOpen: Bool
    let action: () -> Void

    var body: some View {
        HeaderMenuButton(
            title: title,
            icon: icon,
            isOpen: isOpen,
            help: String(localized: "Switch AI model  ⌘P"),
            action: action
        )
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct AIReasoningButton: View {
    let title: String
    let isOpen: Bool
    let action: () -> Void

    var body: some View {
        HeaderMenuButton(
            title: title,
            systemImage: "brain",
            symbolSize: Theme.Size.barBrandIcon,
            isOpen: isOpen,
            help: String(localized: "Change reasoning effort"),
            action: action
        )
        .fixedSize(horizontal: true, vertical: false)
    }
}
