import AppKit
import SwiftUI

/// Bellpull's own dialogs; `NSAlert`'s nested run loop would let hotkeys stack them.
@MainActor
final class DialogController: NSObject, NSWindowDelegate {
    private let settings: AppSettings
    private let onPresentationChanged: (Bool) -> Void
    private let orderPanel: (DialogPanel) -> Void
    private var panel: DialogPanel?
    private var accessory: DialogAccessory?
    private var presentation: (id: UUID, onChoose: (Int) -> Void)?

    init(
        settings: AppSettings, onPresentationChanged: @escaping (Bool) -> Void,
        orderPanel: @escaping (DialogPanel) -> Void = { panel in
            panel.makeKeyAndOrderFront(nil)
            panel.orderFrontRegardless()
        }
    ) {
        self.settings = settings
        self.onPresentationChanged = onPresentationChanged
        self.orderPanel = orderPanel
    }

    func confirm(
        title: String, message: String?, symbol: String?, tone: DialogTone, confirmTitle: String,
        confirmRole: DialogAction.Role, dismissTitle: String = String(localized: "Cancel")
    ) async -> Bool {
        let request = DialogRequest(
            title: title, message: message, symbol: symbol, tone: tone,
            actions: [
                DialogAction(title: confirmTitle, role: confirmRole),
                DialogAction(title: dismissTitle, role: .cancel)
            ],
            defaultIndex: 0, cancelIndex: 1)
        return await present(request) == 0
    }

    /// More than two ways forward; `options` is in dispatch order and the last one is the cancel.
    func choose(
        title: String, message: String?, symbol: String?, options: [DialogAction],
        defaultIndex: Int, tone: DialogTone = .neutral, onPresented: (() -> Void)? = nil
    ) async -> Int {
        let request = DialogRequest(
            title: title, message: message, symbol: symbol, tone: tone, actions: options,
            defaultIndex: defaultIndex, cancelIndex: options.count - 1)
        return await present(request, onPresented: onPresented)
    }

    func notice(title: String, message: String, symbol: String, tone: DialogTone) async {
        let request = DialogRequest(
            title: title, message: message, symbol: symbol, tone: tone,
            actions: [DialogAction(title: String(localized: "OK"), role: .cancel)], defaultIndex: 0,
            cancelIndex: 0)
        _ = await present(request)
    }

    /// Something already went wrong, unlike `confirm`; true if recovery was taken.
    func reportFailure(
        title: String, message: String, symbol: String, recovery: String?
    ) async
        -> Bool
    {
        var actions = [DialogAction(title: String(localized: "OK"), role: .cancel)]
        if let recovery { actions.append(DialogAction(title: recovery)) }
        // ↵ lands on the recovery action when there is one to take, not on the OK dismissal.
        let recoveryIndex = recovery == nil ? nil : actions.count - 1
        let request = DialogRequest(
            title: title, message: message, symbol: symbol, tone: .danger,
            actions: actions, defaultIndex: recoveryIndex ?? 0, cancelIndex: 0)
        return await present(request) == recoveryIndex
    }

    func pickAudioDevice(_ picker: AudioDevicePicker, action: SystemAction) async -> Bool {
        let cancel = DialogAction(title: String(localized: "Cancel"), role: .cancel)
        let select = DialogAction(title: String(localized: "Select"))
        let request = DialogRequest(
            title: action.name, symbol: action.sfSymbol,
            actions: picker.devices.isEmpty ? [cancel] : [select, cancel],
            defaultIndex: 0, cancelIndex: picker.devices.isEmpty ? 0 : 1,
            accessory: .audioDevices(picker))
        return await present(request) != request.cancelIndex
    }

    func pickVolume(current: Float32) async -> Float32? {
        let volume = VolumeState(level: Double(current))
        let request = DialogRequest(
            title: String(localized: "Set Volume"),
            message: String(localized: "Choose the output volume."), symbol: "speaker.wave.2",
            tone: .neutral,
            actions: [
                DialogAction(title: String(localized: "Set Volume")),
                DialogAction(title: String(localized: "Cancel"), role: .cancel)
            ],
            defaultIndex: 0, cancelIndex: 1, accessory: .volume(volume))
        guard await present(request) == 0 else { return nil }
        return Float32(volume.level)
    }

    func fillSnippetArguments(
        snippetName: String, arguments: [SnippetTemplateEngine.MissingArgument]
    ) async -> [String: String]? {
        let state = SnippetArgumentsState(arguments: arguments)
        let request = DialogRequest(
            title: snippetName, message: nil, symbol: "curlybraces", tone: .neutral,
            actions: [
                DialogAction(title: String(localized: "Expand")),
                DialogAction(title: String(localized: "Cancel"), role: .cancel)
            ],
            defaultIndex: 0, cancelIndex: 1, accessory: .snippetArguments(state))
        guard await present(request) == 0 else { return nil }
        return state.values
    }

    func editClipboardText(_ text: String) async -> String? {
        let state = ClipboardEditState(text: text)
        let request = DialogRequest(
            title: String(localized: "Edit Entry"), message: String(localized: "⌘↵ saves."), symbol: nil,
            actions: [
                DialogAction(title: String(localized: "Save")),
                DialogAction(title: String(localized: "Cancel"), role: .cancel)
            ],
            defaultIndex: 0, cancelIndex: 1, accessory: .clipboardText(state))
        guard await present(request) == 0 else { return nil }
        return state.text
    }

    /// The text as typed, nil when cancelled.
    func editClipboardName(_ current: String) async -> String? {
        let state = ClipboardNameState(text: current)
        let request = DialogRequest(
            title: String(localized: "Rename Entry"),
            message: current.isEmpty ? nil : String(localized: "Clear the field to remove the name."),
            symbol: nil,
            actions: [
                DialogAction(title: String(localized: "Save")),
                DialogAction(title: String(localized: "Cancel"), role: .cancel)
            ],
            defaultIndex: 0, cancelIndex: 1, accessory: .clipboardName(state))
        guard await present(request) == 0 else { return nil }
        return state.text
    }

    /// The text as typed, nil when cancelled.
    func editAlias(name: String, current: String) async -> String? {
        let state = AliasEditState(name: name, text: current)
        let request = DialogRequest(
            title: String(localized: "Alias for \(name)"),
            message: current.isEmpty ? nil : String(localized: "Clear the field to remove the alias."),
            symbol: nil,
            actions: [
                DialogAction(title: String(localized: "Save")),
                DialogAction(title: String(localized: "Cancel"), role: .cancel)
            ],
            defaultIndex: 0, cancelIndex: 1, accessory: .alias(state))
        guard await present(request) == 0 else { return nil }
        return state.text
    }

    /// Returns once the recording ended; whatever was pressed is already saved.
    func recordHotKey(
        name: String, action: HotKeyAction, hotKeys: HotKeyManager,
        isAvailable: @escaping @MainActor () -> Bool
    ) async {
        let isBound = hotKeys.binding(for: action) != nil
        var actions = [DialogAction(title: String(localized: "Cancel"), role: .cancel)]
        if isBound { actions.append(DialogAction(title: String(localized: "Remove"))) }
        let request = DialogRequest(
            title: String(localized: "Hotkey for \(name)"),
            message: isBound ? String(localized: "Press ⌫ to remove the hotkey.") : nil,
            symbol: nil, actions: actions, defaultIndex: 0, cancelIndex: 0,
            accessory: .hotKey(
                HotKeyRecordState(action: action, hotKeys: hotKeys, isAvailable: isAvailable)))
        guard await present(request) == 1 else { return }
        hotKeys.setBinding(nil, for: action)
    }

    private func present(_ request: DialogRequest, onPresented: (() -> Void)? = nil) async -> Int {
        let id = UUID()
        let cancelIndex = request.cancelIndex
        return await withTaskCancellationHandler {
            guard !Task.isCancelled else { return cancelIndex }
            return await withCheckedContinuation { continuation in
                guard presentation == nil else { return continuation.resume(returning: cancelIndex) }
                present(request, id: id) { continuation.resume(returning: $0) }
                onPresented?()
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finish(cancelIndex, for: id) }
        }
    }

    private func present(_ request: DialogRequest, id: UUID, onChoose: @escaping (Int) -> Void) {
        presentation = (id, onChoose)
        onPresentationChanged(true)
        let width =
            switch request.accessory {
            case nil, .volume, .hotKey: metrics.size.dialogCompactWidth
            case .snippetArguments(let arguments) where arguments.asksOnlyForChoices:
                metrics.size.dialogCompactWidth
            case .audioDevices, .snippetArguments, .clipboardText, .clipboardName, .alias: metrics.size.dialogWidth
            }
        let content = hostingView(
            DialogView(
                request: request, width: width,
                onChoose: { [weak self] index in
                    self?.finish(index, for: id)
                }),
            width: width, minHeight: 0)
        let panel = DialogPanel(content: content, cornerRadius: metrics.radius.panel)
        panel.handlesArrowKeys = request.accessory?.claimsArrowKeys ?? false
        panel.acceptsLineBreaks = request.accessory?.acceptsLineBreaks ?? false
        panel.handlesTabKey = request.accessory?.claimsTabKey ?? false
        panel.delegate = self
        panel.onKey = { [weak self] key in
            guard let self else { return }
            switch key {
            case .cancel:
                finish(request.cancelIndex, for: id)
            case .confirm:
                finish(request.defaultIndex, for: id)
            case .increment, .decrement:
                switch request.accessory {
                case .volume(let volume):
                    volume.level = VolumeLevel.stepped(volume.level, up: key == .increment)
                case .audioDevices(let picker):
                    picker.pick(picker.choice + (key == .increment ? -1 : 1))
                default: break
                }
            case .tab, .backtab:
                guard case .snippetArguments(let arguments) = request.accessory else { return }
                arguments.moveFocus(backwards: key == .backtab)
            }
        }
        self.panel = panel
        accessory = request.accessory
        panel.placeOnCursorScreen()
        orderPanel(panel)
    }

    private func finish(_ index: Int, for id: UUID) {
        guard let presentation, presentation.id == id else { return }
        self.presentation = nil
        if case .hotKey(let recording) = accessory { recording.end() }
        let closing = panel
        panel = nil
        accessory = nil
        closing?.delegate = nil
        closing?.onKey = nil
        onPresentationChanged(false)
        closing?.orderOut(nil)
        presentation.onChoose(index)
    }

    private var metrics: InterfaceMetrics { settings.interfaceSize.metrics }

    private func hostingView(_ view: some View, width: CGFloat, minHeight: CGFloat) -> NSView {
        let hosting = NSHostingView(
            rootView: AnyView(view.environment(\.metrics, metrics).motionScope()))
        // Measure at the fixed width first: the message wraps, so height follows width.
        hosting.setFrameSize(NSSize(width: width, height: minHeight))
        let fitted = hosting.fittingSize
        hosting.setFrameSize(NSSize(width: width, height: max(fitted.height, minHeight)))
        return hosting
    }

    // MARK: - NSWindowDelegate

    /// After AppKit's own first-responder pick, which a view's focus request can't outlast.
    func windowDidBecomeKey(_ notification: Notification) {
        guard let panel, notification.object as? NSWindow === panel else { return }
        // Not on presenting: the launcher resigning key would end the recording at once.
        if case .hotKey(let recording) = accessory {
            recording.begin(in: panel.contentView) { [weak panel] in panel?.onKey?(.cancel) }
            return
        }
        // A text field must be made first responder by AppKit; SwiftUI's request for one is lost.
        if case .snippetArguments(let arguments) = accessory,
            arguments.arguments.first?.options.isEmpty == false
        {
            arguments.focusFirstArgument()
        } else {
            panel.focusFirstTextField()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let panel, notification.object as? NSWindow === panel else { return }
        panel.onKey?(.cancel)
    }
}
