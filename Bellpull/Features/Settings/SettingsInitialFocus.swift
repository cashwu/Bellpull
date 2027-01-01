import AppKit
import SwiftUI

extension View {
    /// Nothing in the window has focus until the user clicks, tabs or searches.
    func opensWithoutFocus() -> some View {
        background {
            InitialFocus()
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }
}

/// Whenever a window comes on screen with nothing focused, when it opens or after ⌘H, AppKit focuses its
/// `initialFirstResponder`, or the first control when it has none. This view stands in for that control.
private struct InitialFocus: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { InitialFocusView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class InitialFocusView: NSView {
    /// Only for AppKit's pick, made just before the window is visible; later it would be a stop for Tab.
    override var acceptsFirstResponder: Bool { window?.isVisible == false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.initialFirstResponder = self
    }
}
