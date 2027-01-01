import SwiftUI

struct ClipboardScreen: PaletteScreen {
    let store: ClipboardStore
    let core: AppCore
    let vm: PaletteState

    private var metrics: InterfaceMetrics { core.settings.interfaceSize.metrics }
    let openActions: () -> Void
    let scrollToFollow: () -> Void

    var rows: [ClipboardItem] { store.search(vm.query, filter: vm.clipboardFilter) }

    var landingSelection: Int { store.landingIndex(in: vm.query, filter: vm.clipboardFilter) }

    var primaryActionTitle: String {
        if vm.chatPick != nil { return PopoverMenuItem.attachToChatTitle }
        let defaultAction = core.settings.clipboardDefaultAction
        let action = item(at: vm.selection).flatMap { defaultAction.action(for: .return, on: $0) }
        return (action ?? defaultAction).title(pastingInto: pasteTarget)
    }

    /// Nil over a form: the paste goes there, not to the app behind.
    private var pasteTarget: PasteTarget? { vm.returnsToForm ? nil : vm.pasteTarget }

    private func item(at selection: Int) -> ClipboardItem? {
        let rows = rows
        return rows.indices.contains(selection) ? rows[selection] : nil
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let item = item(at: selection) else { return nil }
        return ClipboardActionsMenu.content(item: item, core: core, target: pasteTarget)
    }

    func activate(at selection: Int) {
        guard let item = item(at: selection) else { return }
        activate(item)
    }

    private func activate(_ item: ClipboardItem) {
        if chatActions.claims(item, attaches: true) { return }
        core.clipboardCoordinator.activate(item)
    }

    private var chatActions: ClipboardChatActions { core.clipboardCoordinator.chatActions }

    /// ⇥ would otherwise leave for the launcher and end the pick.
    func tab(at selection: Int, backwards: Bool) -> Bool { vm.chatPick != nil }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        switch shortcut {
        case .commandDelete, .delete:
            delete(at: selection)
            return true
        case .deleteAll:
            deleteAll()
            return true
        case .pin: return pin(at: selection)
        case .favoriteSlot(let index): return activatePinned(at: index)
        case .copyText:
            guard let item = item(at: selection), item.offersTextExtraction else { return false }
            if chatActions.claims(item) { return true }
            core.clipboardCoordinator.copyImageText(item)
            return true
        case .showInFinder:
            guard let item = item(at: selection), item.kind != .text else { return false }
            core.clipboardCoordinator.revealClip(item)
            return true
        case .quickLook:
            guard let item = item(at: selection), item.offersQuickLook else { return false }
            core.clipboardCoordinator.toggleQuickLook(item)
            return true
        case .edit:
            guard let item = item(at: selection), item.kind == .text else { return false }
            Task { await core.clipboardCoordinator.editClip(item) }
            return true
        case .rename:
            guard let item = item(at: selection) else { return false }
            Task { await core.clipboardCoordinator.rename.rename(item) }
            return true
        default: return false
        }
    }

    private func activatePinned(at index: Int) -> Bool {
        guard let item = store.pinnedItem(at: index, in: vm.query, filter: vm.clipboardFilter) else {
            return false
        }
        activate(item)
        return true
    }

    /// ⌘↵ — the action ↵ is not set to.
    func secondary(at selection: Int) -> Bool {
        guard let item = item(at: selection) else { return false }
        if chatActions.claims(item) { return true }
        return core.clipboardCoordinator.activate(item, chord: .command)
    }

    /// ⌃⌘↵ — Paste as Plain Text, or Paste while that is the default.
    func tertiary(at selection: Int) -> Bool {
        guard let item = item(at: selection) else { return false }
        if chatActions.claims(item) { return true }
        return core.clipboardCoordinator.activate(item, chord: .controlCommand)
    }

    /// ⌥↵ — the palette stays up, so a run of entries goes over without re-summoning it.
    func pasteKeepingWindowOpen(at selection: Int) -> Bool {
        guard let item = item(at: selection) else { return false }
        if chatActions.claims(item) { return true }
        core.clipboardCoordinator.pasteKeepingWindowOpen(item)
        return true
    }

    private func pin(at selection: Int) -> Bool {
        guard let item = item(at: selection) else { return false }
        core.clipboardCoordinator.togglePinnedClip(item)
        return true
    }

    /// ⌘⌫ / ⌃X — the screen owns the chord whether or not a row sits under the selection.
    private func delete(at selection: Int) {
        guard let item = item(at: selection) else { return }
        core.clipboardCoordinator.delete(item)
    }

    /// ⌃⇧X — mirrors the Actions row, confirmation included; pinned entries go with the rest.
    private func deleteAll() {
        Task { await core.clipboardCoordinator.deleteAllClips() }
    }

    /// Follow a row the store moved; with a query typed the highlight stays put.
    private func follow(from old: ClipFollowKey, to new: ClipFollowKey) {
        // A nil `old.id` is the first load landing, not a row that moved.
        guard old.id != nil else { return }
        let rows = rows
        if vm.query.trimmingCharacters(in: .whitespaces).isEmpty, old.id != new.id, let id = new.id,
            let index = rows.firstIndex(where: { $0.id == id })
        {
            vm.selection = index
        }
        scrollToFollow()
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(
            content(selection: selection, scroll: scroll)
                .onChange(of: ClipFollowKey(id: store.items.first?.id, token: vm.followToken)) { old, new in
                    follow(from: old, to: new)
                }
        )
    }

    @ViewBuilder
    private func content(selection: Int, scroll: ScrollIntent) -> some View {
        let rows = rows
        // Empty history: centre one message across the panel, not in the list column.
        if rows.isEmpty {
            // Names the filter, so one hiding every entry doesn't read as an empty history.
            EmptyResults(text: vm.clipboardFilter.emptyMessage)
        } else {
            let selected = item(at: selection)
            HStack(spacing: 0) {
                ClipboardList(
                    results: rows,
                    selectedID: selected?.id,
                    scroll: scroll,
                    onSelect: { item in vm.selection = rows.firstIndex(of: item) ?? 0 },
                    onActivate: { activate(at: vm.selection) },
                    onActions: { item in
                        if let index = rows.firstIndex(of: item) { vm.selection = index }
                        openActions()
                    },
                    onDragPayload: { core.clipboardCoordinator.dragPayload(for: $0) },
                    onDropped: { core.paletteCoordinator.dragLanded() }
                )
                .frame(width: metrics.size.clipboardListWidth)
                Rectangle()
                    .fill(Theme.Colors.separator)
                    .frame(width: 1)
                ClipboardPreview(item: selected)
            }
        }
    }
}

/// Change key for the follow-the-moved-row handler, read from the store, not the results.
private struct ClipFollowKey: Equatable {
    let id: ClipboardItem.ID?
    let token: UUID
}

@MainActor
enum ClipboardActionsMenu {
    static func content(item: ClipboardItem, core: AppCore, target: PasteTarget?) -> PopoverMenuContent {
        let chatActions = core.clipboardCoordinator.chatActions
        var items =
            chatActions.attachItem(for: item).map { [$0] }
            ?? pasteItems(item: item, core: core, target: target)
        if let row = chatActions.askItem(for: item) { items.append(row) }
        if item.kind == .text {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Edit Entry"), systemImage: "pencil", startsSection: true,
                    shortcut: "⌘E"
                ) {
                    Task { await core.clipboardCoordinator.editClip(item) }
                })
        }
        items.append(core.clipboardCoordinator.rename.menuItem(for: item))
        items.append(
            PopoverMenuItem(
                title: item.isPinned ? String(localized: "Unpin Entry") : String(localized: "Pin Entry"),
                systemImage: item.isPinned ? "pin.slash" : "pin", shortcut: "⌘."
            ) {
                core.clipboardCoordinator.togglePinnedClip(item)
            })
        // These copy too, and would close the list a chat is picking from.
        let copies = !chatActions.isPicking
        if copies, item.offersTextExtraction {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Copy Text"), systemImage: "doc.text.viewfinder",
                    shortcut: "⇧⌘T"
                ) {
                    core.clipboardCoordinator.copyImageText(item)
                })
        }
        if copies,
            let row = ClipboardQRCodeCopy.menuItem(for: item, perform: core.clipboardCoordinator.copyQRCodes)
        {
            items.append(row)
        }
        if item.kind != .text {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Show in Finder"), systemImage: "folder", shortcut: "⌘F"
                ) {
                    core.clipboardCoordinator.revealClip(item)
                })
        }
        if item.offersQuickLook {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Quick Look"), systemImage: "eye", shortcut: "⌘Y"
                ) {
                    core.clipboardCoordinator.toggleQuickLook(item)
                })
        }
        if item.kind == .file {
            items.append(
                PopoverMenuItem(title: String(localized: "Open"), systemImage: "arrow.up.forward.app") {
                    core.clipboardCoordinator.openClip(item)
                })
        }
        if copies, item.kind == .file {
            items.append(
                PopoverMenuItem(title: String(localized: "Copy Path"), systemImage: "doc.on.clipboard") {
                    core.clipboardCoordinator.copyClipPath(item)
                })
        }
        items.append(
            PopoverMenuItem(
                title: String(localized: "Delete Entry"), systemImage: "trash", startsSection: true,
                shortcut: "⌃X", isDestructive: true
            ) {
                core.clipboardCoordinator.delete(item)
            })
        items.append(core.clipboardCoordinator.recentDeletion.menuItem)
        items.append(
            PopoverMenuItem(
                title: String(localized: "Delete All Entries"), systemImage: "trash", shortcut: "⌃⇧X",
                isDestructive: true
            ) {
                Task { await core.clipboardCoordinator.deleteAllClips() }
            })
        return PopoverMenuContent(
            header: core.clipboardStore.names[item.id].map { String($0.prefix(40)) } ?? headerText(item),
            items: items)
    }

    private static func pasteItems(
        item: ClipboardItem, core: AppCore, target: PasteTarget?
    ) -> [PopoverMenuItem] {
        let defaultAction = core.settings.clipboardDefaultAction
        // Chord order puts the default first, beside the ↵ it answers.
        var items: [PopoverMenuItem] = ClipboardChord.allCases.compactMap { chord in
            defaultAction.action(for: chord, on: item).map { action in
                PopoverMenuItem(
                    title: action.title(pastingInto: target), icon: icon(for: action, target: target),
                    shortcut: chord.label
                ) {
                    core.clipboardCoordinator.perform(action, on: item)
                }
            }
        }
        items.append(
            PopoverMenuItem(
                title: String(localized: "Paste and Keep Window Open"),
                icon: .paste(target, fallback: "macwindow"),
                shortcut: "⌥↵"
            ) {
                core.clipboardCoordinator.pasteKeepingWindowOpen(item)
            })
        return items
    }

    private static func icon(
        for action: ClipboardDefaultAction, target: PasteTarget?
    ) -> PopoverMenuIcon {
        switch action {
        case .paste: .paste(target, fallback: "doc.on.clipboard")
        case .copy: .symbol("doc.on.doc")
        case .pastePlainText: .paste(target, fallback: "doc.plaintext")
        }
    }

    private static func headerText(_ item: ClipboardItem) -> String {
        switch item.kind {
        case .text:
            // Collapse whitespace so a multi-line copy stays a clean one-line title.
            let oneLine = (item.text ?? "").split(whereSeparator: \.isWhitespace).joined(
                separator: " ")
            return String(oneLine.prefix(40))
        case .image: return String(localized: "Image")
        case .file: return (item.filePath as NSString?)?.lastPathComponent ?? String(localized: "File")
        }
    }
}

extension ClipboardDefaultAction {
    func title(pastingInto target: PasteTarget?) -> String {
        guard let target else { return title }
        switch self {
        case .paste: return String(localized: "Paste to \(target.name)")
        case .copy: return title
        case .pastePlainText: return String(localized: "Paste as Plain Text to \(target.name)")
        }
    }
}
