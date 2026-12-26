import SwiftUI

/// An action's own shortcut, matched before the palette's bindings see it.
struct RaycastExtensionShortcutKeys: ViewModifier {
    /// Resolved per press: SwiftUI keeps stale key handlers, and a captured screen keeps its rows.
    let screen: () -> RaycastExtensionCommandScreen?
    let selection: (RaycastExtensionCommandScreen) -> Int

    func body(content: Content) -> some View {
        content.onKeyPress(phases: .down) { press in
            guard !press.modifiers.isEmpty, let screen = screen() else { return .ignored }
            return screen.dispatchShortcut(
                key: ASCIIKeyboardLayout.keyEquivalent(fallingBackTo: press.key),
                modifiers: press.modifiers,
                at: selection(screen)) ? .handled : .ignored
        }
    }
}

/// Keeps a running command in step with the palette: what is typed, what is selected, and leaving.
struct RaycastExtensionPaletteObserver: ViewModifier {
    let screen: RaycastExtensionScreen
    @Environment(PaletteState.self) private var palette
    @Environment(RaycastExtensionManager.self) private var extensions
    @Environment(AppCore.self) private var core

    func body(content: Content) -> some View {
        content
            .modifier(RaycastExtensionSelectionForwarder(screen: screen, selection: palette.selection))
            .onChange(of: palette.query) { _, query in
                // A line break is ⇧↵ on its way to a message; the search field never keeps one.
                guard palette.mode == .raycastCommand, !query.contains("\n") else { return }
                if let handler = screen.searchTextHandler {
                    extensions.dispatch(handler: handler, arguments: [query])
                }
            }
            // Text typed before the first render reaches the command as soon as it can listen.
            .onChange(of: screen.searchTextHandler) { previous, handler in
                guard previous == nil, let handler, !palette.query.isEmpty else { return }
                extensions.dispatch(handler: handler, arguments: [palette.query])
            }
            .onChange(of: palette.mode) { previous, mode in
                guard previous == .raycastCommand, mode != .raycastCommand else { return }
                core.raycastExtensionCoordinator.closeScreen()
            }
    }
}

/// While a form control's list is up it owns navigation: what it lets through stops here.
struct RaycastControlListKeys: ViewModifier {
    @Environment(PaletteState.self) private var palette

    private static let owned: Set<KeyEquivalent> = [
        .upArrow, .downArrow, .leftArrow, .rightArrow, .tab, .escape, .return
    ]

    func body(content: Content) -> some View {
        content.onKeyPress(phases: [.down, .repeat]) { press in
            guard palette.isControlListOpen else { return .ignored }
            let opensActions =
                press.modifiers.contains(.command)
                && ASCIIKeyboardLayout.matches(press.key, character: "k")
            return Self.owned.contains(press.key) || opensActions ? .handled : .ignored
        }
    }
}

struct RaycastExtensionToastSlot: ViewModifier {
    @Environment(\.metrics) private var metrics
    let extensions: RaycastExtensionManager
    let showing: Bool

    func body(content: Content) -> some View {
        let toast = showing ? extensions.toasts.last : nil
        ZStack(alignment: .leading) {
            content
                .opacity(toast == nil ? 1 : 0)
                .allowsHitTesting(toast == nil)
            if let toast {
                RaycastExtensionToastPill(
                    toast: toast, onAction: { extensions.runToastAction(token: $0) },
                    onDismiss: { extensions.hide(toast: toast.id) }
                )
                .padding(.trailing, metrics.spacing.md)
                .id(toast.id)
                .transition(.scale(scale: 0.5, anchor: .leading).combined(with: .opacity))
            }
        }
        .frame(maxWidth: toast == nil ? nil : .infinity, alignment: .leading)
        .animation(.spring(duration: 0.3, bounce: 0.2), value: toast?.id)
    }
}

struct RaycastExtensionFormKeys: ViewModifier {
    let field: RaycastExtensionFormField
    let onActivate: () -> Void
    let onSubmit: () -> Void
    @Environment(PaletteState.self) private var palette

    func body(content: Content) -> some View {
        content.onKeyPress(
            keys: RaycastExtensionFormKey.enterKeys.union([.space]), phases: [.down, .repeat]
        ) { press in
            switch RaycastExtensionFormKey.resolve(
                field: field, key: press.key, modifiers: press.modifiers,
                repeating: press.phase == .repeat, menuOpen: palette.menuOpen,
                composing: palette.isComposing)
            {
            case .activate: onActivate()
            case .submit: onSubmit()
            case .consume: break
            case .ignored: return .ignored
            }
            return .handled
        }
    }
}
