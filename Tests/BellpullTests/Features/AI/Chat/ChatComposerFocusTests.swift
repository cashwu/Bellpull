import AppKit
import SwiftUI
import Testing

@testable import Bellpull

extension AISuite {
    /// R8: a preset can land in the chat already on screen, whose unchanged ID pulls no focus.
    @MainActor
    @Suite("Chat Composer Focus", .timeLimit(.minutes(1)))
    struct ChatComposerFocusTests {
        @Test("E7: asking again pulls focus back into the same chat's composer")
        func aNewRequestPullsFocusBack() async throws {
            let window = ComposerWindow()
            defer { window.close() }
            try await window.settle { window.composerHasFocus }
            let invalidated = window.model.invalidated

            window.focusElsewhere()
            window.model.text = "abc"
            window.update()
            try await window.settle { window.composerText == "abc" }
            await window.drain()
            #expect(!window.composerHasFocus, "an update alone leaves focus where the reader put it")

            window.model.request += 1
            window.update()
            try await window.settle { window.composerHasFocus }
            #expect(window.composerText == "abc")
            #expect(window.model.invalidated == invalidated, "dictation into the field carries on")
        }

        @MainActor
        @Observable
        fileprivate final class Model {
            let chat = UUID()
            var text = ""
            var request = 0
            @ObservationIgnored var invalidated = 0
        }

        private struct Composer: View {
            @Bindable var model: Model
            let handle: ComposerTextViewHandle
            @State private var targeted = false

            var body: some View {
                ChatComposerTextView(
                    text: $model.text, focusKey: model.chat, focusRequest: model.request,
                    maximumTextHeight: 180, handle: handle, isFileDragTargeted: $targeted,
                    onDropFiles: { _ in }, onInvalidate: { _ in model.invalidated += 1 }, onSubmit: {})
            }
        }

        /// Never ordered front, so nothing shows and the Mac's own focus stays put.
        @MainActor
        private final class ComposerWindow {
            let model = Model()
            private let handle = ComposerTextViewHandle()
            private let window: NSWindow
            private let other = NSTextView(frame: NSRect(x: 0, y: 100, width: 500, height: 100))
            private let hosting: NSHostingView<Composer>

            init() {
                window = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: 500, height: 200), styleMask: .borderless,
                    backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                hosting = NSHostingView(rootView: Composer(model: model, handle: handle))
                hosting.frame = NSRect(x: 0, y: 0, width: 500, height: 100)
                let content = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 200))
                content.addSubview(hosting)
                content.addSubview(other)
                window.contentView = content
                update()
            }

            var composerHasFocus: Bool {
                handle.textView != nil && window.firstResponder === handle.textView
            }
            var composerText: String? { handle.textView?.string }

            func focusElsewhere() { window.makeFirstResponder(other) }

            func update() {
                hosting.rootView = Composer(model: model, handle: handle)
                hosting.layoutSubtreeIfNeeded()
            }

            /// Focus moves in a task of its own, queued before this one resumes.
            func drain() async {
                for _ in 0..<20 { await Task.yield() }
            }

            func settle(
                _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
            ) async throws {
                let deadline = ContinuousClock.now + .seconds(5)
                while !condition(), ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(5))
                }
                try #require(condition(), sourceLocation: sourceLocation)
            }

            func close() { window.close() }
        }
    }
}
