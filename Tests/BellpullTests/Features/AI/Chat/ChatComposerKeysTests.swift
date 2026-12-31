import AppKit
import SwiftUI
import Testing

@testable import Bellpull

extension AISuite {
    /// The composer's own keys around an edit. The example numbers are the design's.
    @MainActor
    @Suite("Chat Composer Keys", .timeLimit(.minutes(1)))
    struct ChatComposerKeysTests {
        @Test("E16: ↑ recalls the last question only from an empty field")
        func upRecallsOnlyFromAnEmptyField() throws {
            let field = ComposerField()
            defer { field.close() }
            let textView = try #require(field.handle.textView)
            textView.doCommand(by: #selector(NSResponder.moveUp(_:)))
            #expect(field.model.recalled == 1)

            field.type("one\ntwo")
            textView.setSelectedRange(NSRange(location: 7, length: 0))
            textView.doCommand(by: #selector(NSResponder.moveUp(_:)))
            #expect(field.model.recalled == 1)
            #expect(textView.selectedRange().location == 3, "the caret moves as in any other field")
        }

        @Test("R4: Escape goes to the edit, and is the window's again when there is none", arguments: [true, false])
        func escapeCancelsAnEditFirst(_ editing: Bool) throws {
            let field = ComposerField()
            defer { field.close() }
            field.model.isEditing = editing
            let textView = try #require(field.handle.textView)
            textView.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            #expect(field.model.cancelled == 1)
            #expect(field.window.escaped == (editing ? 0 : 1))
        }

        @MainActor
        @Observable
        fileprivate final class Model {
            let chat = UUID()
            var text = ""
            @ObservationIgnored var isEditing = false
            @ObservationIgnored var recalled = 0
            @ObservationIgnored var cancelled = 0
        }

        private struct Composer: View {
            @Bindable var model: Model
            let handle: ComposerTextViewHandle
            @State private var targeted = false

            var body: some View {
                ChatComposerTextView(
                    text: $model.text, focusKey: model.chat, maximumTextHeight: 180, handle: handle,
                    isFileDragTargeted: $targeted, onDropFiles: { _ in }, onInvalidate: { _ in },
                    onSubmit: {},
                    onRecall: {
                        model.recalled += 1
                        return true
                    },
                    onCancel: {
                        model.cancelled += 1
                        return model.isEditing
                    })
            }
        }

        fileprivate final class EscapeWindow: NSWindow {
            var escaped = 0
            override func cancelOperation(_ sender: Any?) { escaped += 1 }
        }

        /// Never ordered front, so nothing shows.
        @MainActor
        private final class ComposerField {
            let model = Model()
            let handle = ComposerTextViewHandle()
            let window: EscapeWindow
            private let hosting: NSHostingView<Composer>

            init() {
                window = EscapeWindow(
                    contentRect: NSRect(x: 0, y: 0, width: 500, height: 200), styleMask: .borderless,
                    backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                hosting = NSHostingView(rootView: Composer(model: model, handle: handle))
                window.contentView = hosting
                update()
            }

            func type(_ text: String) {
                model.text = text
                update()
            }

            func update() {
                hosting.rootView = Composer(model: model, handle: handle)
                hosting.layoutSubtreeIfNeeded()
            }

            func close() { window.close() }
        }
    }
}
