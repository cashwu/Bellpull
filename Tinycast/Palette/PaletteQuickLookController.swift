import AppKit
import Carbon.HIToolbox
import QuickLookUI

/// The system Quick Look window, over a palette that stays up behind it.
@MainActor
final class PaletteQuickLookController: NSObject {
    var onKeyLost: (() -> Void)?
    /// The panel is on its way out, and what is typed next belongs to the palette.
    var onClose: (() -> Void)?
    /// A bare arrow pressed in the panel; false leaves it to the system.
    var onArrow: ((Int, PaletteAxis) -> Bool)?
    private var item: PreviewItem?
    private var keyObserver: NotificationToken?
    /// From `close()` until control ends: the panel still reports itself visible while it animates out.
    private var isClosing = false

    /// False once closing: a second `orderOut` during the animation brings the panel back.
    var isVisible: Bool {
        !isClosing && isOnScreen
    }

    private var isOnScreen: Bool {
        QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible
    }

    var previewedURL: URL? { isVisible ? item?.previewItemURL : nil }

    var acceptsControl: Bool { item != nil }

    func toggle(_ url: URL, title: String? = nil) {
        // Ordered front while it animates out, the panel takes key but still goes.
        guard !(isClosing && isOnScreen) else { return }
        guard !isVisible || item?.previewItemURL != url else {
            close()
            return
        }
        item = PreviewItem(url: url, title: title)
        guard let panel = QLPreviewPanel.shared() else { return }
        isClosing = false
        // Takes key as the palette does: macOS may refuse to activate an accessory app.
        panel.styleMask.insert(.nonactivatingPanel)
        if panel.isVisible { panel.reloadData() }
        panel.makeKeyAndOrderFront(nil)
    }

    /// Shows another file in the open panel without taking key; nil closes it.
    func follow(_ url: URL?) {
        guard isVisible, url != previewedURL else { return }
        guard let url else { return close() }
        item = PreviewItem(url: url, title: nil)
        QLPreviewPanel.shared().reloadData()
    }

    func close() {
        guard isVisible else { return }
        isClosing = true
        QLPreviewPanel.shared().orderOut(nil)
        onClose?()
    }

    /// Escape and Space ahead of the panel, whose own close keeps key until the animation ends.
    /// Its delegate never sees them.
    func closes(on event: NSEvent) -> Bool {
        guard isVisible, let panel = QLPreviewPanel.shared(), event.window === panel,
            !panel.isInFullScreenMode, !(panel.firstResponder is NSText), Self.isClosingKey(event)
        else { return false }
        close()
        return true
    }

    static func isClosingKey(_ event: NSEvent) -> Bool {
        event.type == .keyDown && !event.isARepeat
            && [kVK_Escape, kVK_Space].contains(Int(event.keyCode))
            && event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift])
    }

    func beginControl(of panel: QLPreviewPanel) {
        panel.dataSource = self
        panel.delegate = self
        panel.level = .dialog
        panel.collectionBehavior.insert(.fullScreenAuxiliary)
        observeKeyLoss(of: panel)
    }

    func endControl(of panel: QLPreviewPanel) {
        panel.dataSource = nil
        panel.delegate = nil
        keyObserver = nil
        item = nil
        isClosing = false
    }

    /// Key moves between the palette and the panel, so only its leaving both is a click away.
    func noteKeyLost() {
        DispatchQueue.main.async { [weak self] in
            guard let self, isVisible, NSApp.keyWindow == nil else { return }
            onKeyLost?()
        }
    }

    private func observeKeyLoss(of panel: QLPreviewPanel) {
        let center = NotificationCenter.default
        let token = center.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.noteKeyLost() }
        }
        keyObserver = NotificationToken(token, center: center)
    }
}

extension PaletteQuickLookController: @MainActor QLPreviewPanelDataSource {
    func numberOfPreviewItems(in panel: QLPreviewPanel?) -> Int { item == nil ? 0 : 1 }

    func previewPanel(_ panel: QLPreviewPanel?, previewItemAt index: Int) -> (any QLPreviewItem)? {
        item
    }
}

extension PaletteQuickLookController: @MainActor QLPreviewPanelDelegate {
    func previewPanel(_ panel: QLPreviewPanel?, handle event: NSEvent?) -> Bool {
        if let event, let arrow = Self.arrow(for: event) { return onArrow?(arrow.delta, arrow.axis) == true }
        guard let event, event.type == .keyDown, event.modifierFlags.contains(.command),
            ASCIIKeyboardLayout.character(for: event)?.lowercased() == "y"
        else { return false }
        if !event.isARepeat { close() }
        return true
    }

    private static func arrow(for event: NSEvent) -> (delta: Int, axis: PaletteAxis)? {
        guard event.type == .keyDown,
            event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift])
        else { return nil }
        switch Int(event.keyCode) {
        case kVK_LeftArrow: return (-1, .horizontal)
        case kVK_RightArrow: return (1, .horizontal)
        case kVK_UpArrow: return (-1, .vertical)
        case kVK_DownArrow: return (1, .vertical)
        default: return nil
        }
    }
}

private final class PreviewItem: NSObject, QLPreviewItem {
    let previewItemURL: URL?
    let previewItemTitle: String?

    init(url: URL, title: String?) {
        previewItemURL = url
        previewItemTitle = title
    }
}
