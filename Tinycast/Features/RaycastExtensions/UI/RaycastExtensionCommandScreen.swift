import SwiftUI

/// `RaycastExtensionScreen` decides the row order; this maps `selection` 1:1 onto visible rows.
struct RaycastExtensionCommandScreen: PaletteScreen {
    let screen: RaycastExtensionScreen
    let extensions: RaycastExtensionManager
    let vm: PaletteState
    let openActions: () -> Void
    /// Brings a field ⇥ landed on into view.
    let scrollToFollow: () -> Void

    /// `assets/` of the running extension, so the icons it names resolve.
    var assetsPath: String? {
        guard let name = extensions.running?.extensionName,
            let owner = extensions.extensionNamed(name)
        else { return nil }
        return owner.assetsPath
    }

    /// Selectable rows only: a section header is drawn but never landed on, and so is a separator.
    var rows: [RaycastExtensionScreen.Item] { screen.items }

    /// A form owns the whole keyboard: its fields are the text, so the search field steps aside.
    var hidesSearchField: Bool { isForm }

    var landingSelection: Int {
        extensions.landingSelection(for: vm.query, rowCount: rows.count)
    }

    /// A form or rowless Detail's primary action stands even with no row to land on.
    var actsWithoutRows: Bool { needsPreferences || isForm || screen.kind == .detail }

    private var needsPreferences: Bool {
        if case .needsPreferences = extensions.state { return true }
        return false
    }

    /// A text area edits with ↑/↓ itself, so only ⇥ leaves it.
    func ownsVerticalKeys(at selection: Int) -> Bool {
        guard isForm, rows.indices.contains(selection) else { return false }
        return RaycastExtensionFormField(type: rows[selection].node.type).ownsVerticalKeys
    }

    /// ⇥ / ⇧⇥ walk the fields, wrapping at either end as Raycast's form does.
    func tab(at selection: Int, backwards: Bool) -> Bool {
        guard isForm else { return false }
        guard !rows.isEmpty else { return true }
        vm.selection = (selection + (backwards ? -1 : 1) + rows.count) % rows.count
        scrollToFollow()
        return true
    }

    /// ⌘↵ submits a form; a bare Return belongs to the field that has the keyboard.
    func submitsForm(on press: KeyPress) -> Bool {
        isForm && !vm.isComposing && !vm.isEditingField
            && press.modifiers.intersection([.command, .option, .control, .shift]) == .command
    }

    /// A Grid needs both axes: without this ↓ walks sideways one tile at a time.
    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        guard case .grid(let layout) = screen.kind, !rows.isEmpty else { return nil }
        switch axis {
        case .vertical:
            let geometry = RaycastExtensionGridGeometry(
                counts: screen.sectionCounts, columns: layout.columns)
            return delta > 0 ? geometry.down(from: selection) : geometry.up(from: selection)
        case .horizontal:
            return min(max(selection + delta, 0), rows.count - 1)
        }
    }

    private func primaryAction(at selection: Int) -> RaycastExtensionAction? {
        RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: selection)).first
    }

    /// A submenu reached first is a grouping device, so its title stands in for the leaf's.
    var primaryActionTitle: String {
        if needsPreferences { return String(localized: "Configure Extension") }
        let primary = primaryAction(at: vm.selection)
        return primary?.enclosingSubmenuTitle ?? primary?.title ?? String(localized: "Run")
    }

    func hasPrimaryAction(at selection: Int) -> Bool {
        needsPreferences || primaryAction(at: selection) != nil
    }

    /// A form usually ships one Submit action, and a one-row ⌘K panel is noise beside its pill.
    func hasActions(at selection: Int) -> Bool {
        guard !needsPreferences else { return false }
        guard isForm else { return hasPrimaryAction(at: selection) }
        return RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: selection)).count > 1
    }

    /// A form's pill stands even with no field to land on: the action belongs to the screen.
    var isForm: Bool {
        if case .form = screen.kind { return true }
        return false
    }

    /// A command's rows carry tinted icons and its panel scrolls; a menu row cannot.
    func menuContent(
        at selection: Int, searchQuery: ActionMenuSearchQuery, menuSelection: Binding<Int>,
        onActivate: @escaping (Int) -> Void
    ) -> PaletteMenuContent? {
        let actions = RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: selection))
        guard !actions.isEmpty else { return nil }
        var pendingSection = false
        var filteredActions: [RaycastExtensionAction] = []
        var filteredSectionStarts: [Bool] = []
        var bestMatch: (index: Int, score: Int)?
        for action in actions {
            if action.startsSection { pendingSection = true }
            guard let score = searchQuery.score(action.title) else { continue }
            filteredSectionStarts.append(pendingSection && !filteredActions.isEmpty)
            filteredActions.append(action)
            pendingSection = false
            if score > (bestMatch?.score ?? .min) {
                bestMatch = (filteredActions.count - 1, score)
            }
        }
        let screen = screen
        let assetsPath = assetsPath
        let extensions = extensions
        var items = RaycastExtensionActionsMenu.rows(filteredActions, assetsPath: assetsPath)
        for index in items.indices { items[index].startsSection = filteredSectionStarts[index] }
        return PaletteMenuContent(
            rowCount: filteredActions.count, preferredSelection: bestMatch?.index,
            view: { _ in
                AnyView(
                    RaycastExtensionActionsPanel(
                        header: RaycastExtensionActionsMenu.header(screen: screen, selection: selection),
                        items: items, selection: menuSelection, onActivate: onActivate,
                        shortcutRow: { key, modifiers in
                            filteredActions.firstIndex { $0.matches(key: key, modifiers: modifiers) }
                        }))
            },
            activate: { index in
                guard let handler = filteredActions[index].handler else { return }
                extensions.dispatch(handler: handler)
            })
    }

    func activate(at selection: Int) {
        if needsPreferences {
            extensions.openPreferences(scope: "extension")
            return
        }
        guard let primary = primaryAction(at: selection) else { return }
        if primary.enclosingSubmenuTitle != nil {
            vm.selection = selection
            openActions()
            return
        }
        guard let handler = primary.handler else { return }
        extensions.dispatch(handler: handler)
    }

    func secondary(at selection: Int) -> Bool { false }

    /// The `searchBarAccessory` dropdown; an empty one states and opens nothing, so it is none.
    var searchAccessory: RaycastExtensionSearchAccessory? {
        guard let accessory = RaycastExtensionSearchAccessory(node: screen.searchBarAccessory),
            !accessory.items.isEmpty
        else { return nil }
        return accessory
    }

    /// The header control for it, as an opaque box the palette only seats and toggles.
    func searchAccessoryButton(
        _ accessory: RaycastExtensionSearchAccessory, isOpen: Bool, action: @escaping () -> Void
    ) -> AnyView {
        AnyView(
            RaycastExtensionSearchAccessoryButton(
                accessory: accessory, value: extensions.accessorySelection(accessory),
                assetsPath: assetsPath, isOpen: isOpen, action: action))
    }

    /// Its choices as a palette menu, so the arrows, ↵, Escape and the click-away come free.
    func searchAccessoryMenu(
        searchQuery: ActionMenuSearchQuery, menuSelection: Binding<Int>,
        onActivate: @escaping (Int) -> Void
    ) -> PaletteMenuContent? {
        guard let accessory = searchAccessory else { return nil }
        var items: [RaycastExtensionPickerItem] = []
        var bestMatch: (index: Int, score: Int)?
        for item in accessory.items {
            guard let score = searchQuery.score(item.title) else { continue }
            items.append(item)
            if score > (bestMatch?.score ?? .min) {
                bestMatch = (items.count - 1, score)
            }
        }
        let chosen = extensions.accessorySelection(accessory).map { Set([$0]) } ?? []
        let assetsPath = assetsPath
        let extensions = extensions
        return PaletteMenuContent(
            rowCount: items.count, preferredSelection: bestMatch?.index,
            view: { _ in
                AnyView(
                    RaycastExtensionPickerList(
                        items: items, selection: menuSelection.wrappedValue,
                        chosen: chosen, assetsPath: assetsPath,
                        width: RaycastExtensionSearchAccessoryButton.listWidth,
                        searchPlaceholder: String(localized: "Search…"), onSelect: onActivate,
                        onHighlight: { menuSelection.wrappedValue = $0 }))
            },
            activate: { index in
                extensions.chooseAccessorySelection(accessory, value: items[index].value)
            })
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(
            RaycastExtensionCommandView(
                screen: screen,
                state: extensions.state,
                selection: selection,
                assetsPath: assetsPath,
                scroll: scroll,
                onSelect: { vm.selection = $0 },
                onActivate: { activate(at: $0) },
                onActions: { index in
                    vm.selection = index
                    openActions()
                },
                onFieldChange: { field, value in
                    guard let handler = field.handler("onTinycastChange") else { return }
                    extensions.dispatch(handler: handler, arguments: [value])
                }
            )
            .onChange(of: vm.query) { _, query in extensions.searchQueryChanged(to: query) })
    }

    /// Matched before the palette's own handling; true when an action fired.
    func dispatchShortcut(key: KeyEquivalent, modifiers: EventModifiers, at selection: Int) -> Bool {
        let actions = RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: selection))
        guard
            let handler = actions.first(where: { $0.matches(key: key, modifiers: modifiers) })?
                .handler
        else { return false }
        extensions.dispatch(handler: handler)
        return true
    }
}
