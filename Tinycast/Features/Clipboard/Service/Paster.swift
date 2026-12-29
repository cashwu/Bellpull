import AppKit
import Carbon.HIToolbox

enum Paster {
    /// Stamped on Tinycast's own synthetic keystrokes so the snippet keyword tap can skip them.
    static let tinycastEventTag: Int64 = 0x54494E59

    /// Covers the gap between `activate()` returning and the target app accepting a keystroke.
    private static let activationDelay: TimeInterval = 0.08

    /// Shorter: no activation to wait on, only the pasteboard write reaching the target's process.
    private static let directPostDelay: TimeInterval = 0.05

    enum Delivery {
        case activate(delay: TimeInterval = activationDelay)
        case inPlace
    }

    @MainActor @discardableResult
    static func paste(
        _ item: ClipboardItem, store: ClipboardStore, into target: InjectionTarget?,
        completion: @escaping @MainActor (Bool, Int) -> Void
    ) -> Bool {
        guard copy(item, store: store) else { return false }
        pasteContents(into: target, completion: completion)
        return true
    }

    /// Paste only the item's text, so a file arrives as its path and the receiver's style applies.
    @MainActor @discardableResult
    static func pastePlainText(
        _ item: ClipboardItem, store: ClipboardStore, into target: InjectionTarget?,
        completion: @escaping @MainActor (Bool, Int) -> Void
    ) -> Bool {
        guard let text = item.plainText else { return false }
        pasteString(text, into: target, completion: completion)
        store.promote(item)
        return true
    }

    /// Put the item on the pasteboard without pasting; the marker stops re-capture.
    @MainActor @discardableResult
    static func copy(
        _ item: ClipboardItem, store: ClipboardStore, to pb: NSPasteboard = .general
    ) -> Bool {
        guard write(item, store: store, to: pb) else { return false }
        store.promote(item)
        return true
    }

    /// Put a string on the pasteboard unmarked, so it enters history like any other copy.
    @MainActor @discardableResult
    static func copyPlainText(_ text: String, to pb: NSPasteboard = .general) -> Bool {
        pb.clearContents()
        pb.declareTypes([.string], owner: nil)
        return pb.setString(text, forType: .string)
    }

    @MainActor
    static func pasteString(
        _ text: String, into target: InjectionTarget?, delivery: Delivery = .activate(),
        completion: (@MainActor (Bool, Int) -> Void)? = nil
    ) {
        copyString(text)
        pasteContents(into: target, delivery: delivery, completion: completion)
    }

    @MainActor
    static func pasteFile(_ url: URL, into target: InjectionTarget?) {
        PasteboardFiles.write(url, to: .general)
        pasteContents(into: target)
    }

    @MainActor
    static func copyString(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.string, ClipboardManager.internalType], owner: nil)
        pb.setString(text, forType: .string)
        pb.setData(Data(), forType: ClipboardManager.internalType)
    }

    /// A nonactivating editor can own the caret while another app is frontmost.
    @MainActor
    static func pasteContents(
        into target: InjectionTarget?, delivery: Delivery = .activate(),
        on board: NSPasteboard = .general,
        canPost: @escaping @MainActor (NSRunningApplication, Bool) -> Bool = {
            canSendCommand(to: $0, prompt: $1)
        },
        post: @escaping @MainActor (pid_t) -> Bool = postCommandV,
        completion: (@MainActor (Bool, Int) -> Void)? = nil
    ) {
        let count = board.changeCount
        if let editor = target?.ownEditor {
            let ready =
                editor.isEditable && editor.window?.isVisible == true
                && editor.window?.firstResponder === editor
            if ready { editor.paste(nil) }
            completion?(ready, count)
            return
        }
        guard let app = target?.externalApp, canPost(app, true) else {
            completion?(false, count)
            return
        }
        let pid = app.processIdentifier
        let delay: TimeInterval
        switch delivery {
        case .activate(let interval):
            app.activate()
            delay = interval
        case .inPlace:
            delay = directPostDelay
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard board.changeCount == count, !app.isTerminated,
                NSRunningApplication(processIdentifier: pid) == app, canPost(app, false)
            else {
                completion?(false, count)
                return
            }
            if case .activate = delivery, NSWorkspace.shared.frontmostApplication != app {
                completion?(false, count)
                return
            }
            let posted = post(pid)
            completion?(posted, count)
        }
    }

    /// Whether a paste failed with its item still on the pasteboard, so ⌘V by hand finishes it.
    @MainActor
    static func needsManualPaste(
        delivered: Bool, count: Int, on board: NSPasteboard = .general
    ) -> Bool {
        !delivered && board.changeCount == count
    }

    /// Whether anything was written; a vanished item leaves the pasteboard untouched.
    @MainActor @discardableResult
    static func write(
        _ item: ClipboardItem, store: ClipboardStore, to pb: NSPasteboard = .general
    ) -> Bool {
        switch item.kind {
        case .text:
            guard let text = item.text else { return false }
            pb.clearContents()
            pb.declareTypes([.string, ClipboardManager.internalType], owner: nil)
            pb.setString(text, forType: .string)
        case .image:
            guard let url = store.imageURL(for: item),
                let data = try? Data(contentsOf: url, options: .mappedIfSafe)
            else {
                return false
            }
            pb.clearContents()
            pb.declareTypes([.png, .fileURL, ClipboardManager.internalType], owner: nil)
            pb.setData(data, forType: .png)
            // A text-only receiver ignores image data but pastes a file URL as its path.
            pb.setData(url.dataRepresentation, forType: .fileURL)
        case .file:
            guard let url = store.fileURL(for: item),
                FileManager.default.fileExists(atPath: url.path)
            else { return false }
            pb.clearContents()
            pb.declareTypes([.fileURL, .string, ClipboardManager.internalType], owner: nil)
            pb.setData(url.dataRepresentation, forType: .fileURL)
            // Both types: a file-taking app receives the file, a text field receives the path.
            pb.setString(url.path, forType: .string)
        }
        pb.setData(Data(), forType: ClipboardManager.internalType)
        return true
    }

    static func canSendCommand(
        _ command: Command = .paste, to app: NSRunningApplication, prompt: Bool,
        secureInputEnabled: () -> Bool = IsSecureEventInputEnabled,
        canControl: (NSRunningApplication, Bool) -> Bool = { Permissions.canControl($0, prompt: $1) }
    ) -> Bool {
        command.isAllowed(secureInputEnabled) && canControl(app, prompt)
    }

    @MainActor
    static func postCommandV(toPid pid: pid_t) -> Bool {
        postCommand(.paste, toPid: pid)
    }

    /// Synthesize ⌘C, for reading a selection an app will not surface over Accessibility.
    @MainActor
    static func postCommandC(toPid pid: pid_t) -> Bool {
        postCommand(.copy, toPid: pid)
    }

    enum Command {
        case copy, paste

        var key: CGKeyCode {
            switch self {
            case .copy: CGKeyCode(kVK_ANSI_C)
            case .paste: CGKeyCode(kVK_ANSI_V)
            }
        }

        /// A focused password field holds Secure Input and still accepts a synthetic ⌘V, so only
        /// reading a selection stops for it.
        func isAllowed(_ secureInputEnabled: () -> Bool) -> Bool {
            self == .paste || !secureInputEnabled()
        }
    }

    @MainActor
    static func postCommand(
        _ command: Command, toPid pid: pid_t,
        secureInputEnabled: () -> Bool = IsSecureEventInputEnabled,
        send: (CGEvent, pid_t) -> Void = { $0.postToPid($1) }
    ) -> Bool {
        guard command.isAllowed(secureInputEnabled) else { return false }
        let source = CGEventSource(stateID: .combinedSessionState)

        guard let down = CGEvent(keyboardEventSource: source, virtualKey: command.key, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: command.key, keyDown: false)
        else { return false }

        down.flags = .maskCommand
        up.flags = .maskCommand
        down.setIntegerValueField(.eventSourceUserData, value: tinycastEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: tinycastEventTag)

        send(down, pid)
        send(up, pid)
        return true
    }
}
