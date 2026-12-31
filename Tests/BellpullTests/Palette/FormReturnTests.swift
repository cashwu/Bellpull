import AppKit
import SwiftUI
import Testing

@testable import Tinycast

extension PaletteSuite {
    /// Real forms in the real panel, never shown: leaves for Clipboard History and comes back.
    @MainActor
    @Suite("Form Return")
    final class FormReturnTests {
        private let scratch: ScratchDefaults
        private let directory: ScratchDirectory
        private let board = NSPasteboard.withUniqueName()
        private let state = PaletteState()
        private var panel: PalettePanel?

        init() throws {
            scratch = try ScratchDefaults("form-return")
            directory = try ScratchDirectory("form-return")
        }

        isolated deinit {
            panel?.contentView = nil
            panel?.close()
            board.releaseGlobally()
        }

        enum Form: CaseIterable {
            /// Below a link taller than the panel.
            case lowQuicklinkName
            case quicklinkLink, quicklinkName, snippetText, snippetName, argumentName, eventLocation, eventNotes

            var isMultiline: Bool { [.snippetText, .eventNotes].contains(self) }
        }

        @Test("E17, E20, E21: a paste replaces the selection in the field it left", arguments: Form.allCases)
        func aPasteLandsInTheFieldItLeft(_ form: Form) async throws {
            let text = try await open(form, text: "abcdef", selecting: NSRange(location: 2, length: 2))
            paste("X")
            try await openHistory()
            state.popToForm(pasting: board.changeCount)
            try await settle()

            #expect(text() == "abXef")
            #expect(try editor().string == "abXef")
            #expect(try editor().selectedRange() == NSRange(location: 3, length: 0))
            #expect(state.formReturn == nil)
            try editor().insertText("y", replacementRange: try editor().selectedRange())
            #expect(text() == "abXyef", "typing goes on after the paste")
        }

        @Test("E20: only a single-line field turns line breaks into spaces", arguments: Form.allCases)
        func lineBreaksFollowTheField(_ form: Form) async throws {
            let text = try await open(form, text: "abcdef", selecting: NSRange(location: 2, length: 2))
            paste("first\nsecond")
            try await openHistory()
            state.popToForm(pasting: board.changeCount)
            try await settle()
            let keepsBreaks = form.isMultiline || form == .quicklinkLink
            #expect(text() == (keepsBreaks ? "abfirst\nsecondef" : "abfirst secondef"))
        }

        @Test("E18: going back keeps the text and its selection", arguments: Form.allCases)
        func goingBackRestoresTheSelection(_ form: Form) async throws {
            let text = try await open(form, text: "abcdef", selecting: NSRange(location: 2, length: 2))
            paste("X")
            try await openHistory()
            #expect(state.pop())
            try await settle()
            #expect(text() == "abcdef")
            #expect(try editor().selectedRange() == NSRange(location: 2, length: 2))
        }

        @Test(
            "R13, R14: a form longer than the panel comes back scrolled to the field's selection",
            arguments: [5, 60, 119], [false, true])
        func aLongFormScrollsBackToItsSelection(_ line: Int, _ pastes: Bool) async throws {
            // Wrapped lines among short ones: a height estimated from either is wrong.
            let lines = (0..<120).map { $0.isMultiple(of: 3) ? String(repeating: "wrap ", count: 60) : "line" }
            let start = lines[..<line].reduce(0) { $0 + $1.utf16.count + 1 }
            _ = try await open(
                .snippetText, text: lines.joined(separator: "\n"),
                selecting: NSRange(location: start, length: 4))
            paste(String(repeating: "pasted\n", count: 40) + "end")
            try await openHistory()
            state.popToForm(pasting: pastes ? board.changeCount : nil)
            try await settle()
            let editor = try editor()
            let window = try #require(editor.window)
            let onScreen = editor.firstRect(forCharacterRange: editor.selectedRange(), actualRange: nil)
            let selection = editor.convert(window.convertFromScreen(onScreen), from: nil)
            #expect(editor.visibleRect.height < editor.bounds.height)
            #expect(selection.height > 0, "text scrolled out of view has no rect")
            #expect(editor.visibleRect.minY <= selection.minY && selection.maxY <= editor.visibleRect.maxY)
        }

        @Test(
            "R13, R14: text wider than its field comes back scrolled to the caret",
            arguments: [140, 280], [false, true])
        func wideTextScrollsBackToItsCaret(_ caret: Int, _ pastes: Bool) async throws {
            _ = try await open(
                .quicklinkName, text: String(repeating: "abc ", count: 70),
                selecting: NSRange(location: caret, length: 0))
            paste("X")
            try await openHistory()
            state.popToForm(pasting: pastes ? board.changeCount : nil)
            try await settle()
            let editor = try editor()
            let window = try #require(editor.window)
            // macOS 27.3 gives a caret at the end of the text no rect, and clips the others to what is
            // visible: check the last character instead, and that the text's own end is in view.
            var range = editor.selectedRange()
            let isAtEnd = range.location == (editor.string as NSString).length
            if isAtEnd { range = NSRange(location: range.location - 1, length: 1) }
            let onScreen = editor.firstRect(forCharacterRange: range, actualRange: nil)
            var caretX = editor.convert(window.convertFromScreen(onScreen), from: nil).minX
            if isAtEnd { caretX = editor.bounds.maxX }
            #expect(onScreen.height > 0, "text scrolled out of view has no rect")
            #expect(editor.visibleRect.minX > 0)
            #expect(editor.visibleRect.minX <= caretX && caretX <= editor.visibleRect.maxX)
        }

        @Test("R13, R14: a single-line field low in a long form comes back into view", arguments: [false, true])
        func aLowSingleLineFieldScrollsBack(_ pastes: Bool) async throws {
            _ = try await open(.lowQuicklinkName, text: "abc", selecting: NSRange(location: 1, length: 1))
            paste("X")
            try await openHistory()
            state.popToForm(pasting: pastes ? board.changeCount : nil)
            try await settle()
            let field = try #require(try editor().delegate as? NSView)
            #expect(field.visibleRect.height == field.bounds.height)
        }

        @Test(
            "R14: a file or an image arrives as its path",
            arguments: [Form.quicklinkName, .snippetText], [false, true])
        func aFilePastesItsPath(_ form: Form, _ isImage: Bool) async throws {
            let text = try await open(form, text: "ab", selecting: NSRange(location: 1, length: 0))
            board.clearContents()
            board.declareTypes(isImage ? [.png, .fileURL] : [.fileURL], owner: nil)
            if isImage { board.setData(Data("png".utf8), forType: .png) }
            board.setData(URL(filePath: "/etc/hosts").dataRepresentation, forType: .fileURL)
            try await openHistory()
            state.popToForm(pasting: board.changeCount)
            try await settle()
            #expect(text() == "a/etc/hostsb")
        }

        @Test("E34: a newer copy, or a screen opened first, is never pasted into")
        func aStalePasteIsDropped() async throws {
            let text = try await open(
                .quicklinkName, text: "abcdef", selecting: NSRange(location: 2, length: 2))
            paste("X")
            let count = board.changeCount
            try await openHistory()
            state.popToForm(pasting: count)
            paste("newer")
            try await settle()
            #expect(text() == "abcdef")
            #expect(try editor().selectedRange() == NSRange(location: 2, length: 2))

            try await openHistory()
            state.popToForm(pasting: board.changeCount)
            state.push(mode: .fileSearch)
            try await wait()
            #expect(text() == "abcdef")
            #expect(try editor().string.isEmpty)
            #expect(state.query.isEmpty)
        }

        @Test("R17: a control outside the text fields has no selection to come back to")
        func aCheckboxHasNoTextSelection() async throws {
            let quicklink = QuicklinkEditorSession(quicklink: nil)
            quicklink.focusedField = .pin
            state.prepare(mode: .quicklinkEditor)
            try mount(quicklink: quicklink)
            try await wait()
            let panel = try #require(panel)
            #expect(panel.formFieldSelection == nil)
        }

        @Test(
            "E28: text still being composed is neither lost nor doubled",
            arguments: [Form.quicklinkName, .snippetText])
        func markedTextSurvivesTheTrip(_ form: Form) async throws {
            let text = try await open(form, text: "ab", selecting: NSRange(location: 1, length: 0))
            try editor().setMarkedText(
                "ㄋㄧ", selectedRange: NSRange(location: 2, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0))
            try await openHistory()
            #expect(text() == "aㄋㄧb")
            #expect(state.pop())
            try await settle()
            #expect(text() == "aㄋㄧb")
            #expect(try editor().string == "aㄋㄧb")
            #expect(try editor().selectedRange() == NSRange(location: 3, length: 0))
        }

        // MARK: - Harness

        private func paste(_ text: String) {
            board.clearContents()
            board.setString(text, forType: .string)
        }

        private func openHistory() async throws {
            let panel = try #require(panel)
            state.push(mode: .clipboard, fieldSelection: panel.formFieldSelection)
            try await settle()
        }

        private func editor() throws -> NSTextView {
            try #require(panel?.firstResponder as? NSTextView)
        }

        /// Opens `form` on one field and returns how to read what that field is bound to.
        private func open(
            _ form: Form, text: String, selecting range: NSRange
        ) async throws -> () -> String {
            let quicklink = QuicklinkEditorSession(quicklink: nil)
            let snippet = SnippetEditorSession(record: nil)
            let command = CustomCommandEditorSession(command: nil)
            let event = EventEditorSession()
            let read: () -> String
            switch form {
            case .quicklinkLink, .quicklinkName, .lowQuicklinkName:
                if form == .lowQuicklinkName {
                    quicklink.link = "https://a.com/" + String(repeating: "x", count: 4000)
                }
                quicklink.focusedField = form == .quicklinkLink ? .link : .name
                if form == .quicklinkLink { quicklink.link = text } else { quicklink.name = text }
                read = { form == .quicklinkLink ? quicklink.link : quicklink.name }
                state.prepare(mode: .quicklinkEditor)
            case .snippetText, .snippetName:
                snippet.focusedField = form == .snippetText ? .template : .name
                if form == .snippetText { snippet.text = text } else { snippet.name = text }
                read = { form == .snippetText ? snippet.text : snippet.name }
                state.prepare(mode: .snippetEditor)
            case .argumentName:
                let argument = CustomCommandEditorSession.ArgumentDraft(name: text, isOptional: false)
                command.arguments = [argument]
                command.focusedField = .argumentName(argument.id)
                read = { command.arguments[0].name }
                state.prepare(mode: .customCommandEditor)
            case .eventLocation, .eventNotes:
                event.focusedField = form == .eventLocation ? .location : .notes
                if form == .eventLocation { event.draft.location = text } else { event.draft.notes = text }
                read = { form == .eventLocation ? event.draft.location : event.draft.notes }
                state.prepare(mode: .eventEditor)
            }
            try mount(quicklink: quicklink, snippet: snippet, command: command, event: event)
            try await settle()
            try editor().setSelectedRange(range)
            return read
        }

        private func mount(
            quicklink: QuicklinkEditorSession, snippet: SnippetEditorSession = .init(record: nil),
            command: CustomCommandEditorSession = .init(command: nil), event: EventEditorSession = .init()
        ) throws {
            let settings = AppSettings(defaults: scratch.defaults, domain: scratch.name)
            let index = AppIndex(
                ranking: LauncherRankingStore(fileURL: directory.url.appending(path: "ranking.json")),
                aliases: AliasStore(defaults: scratch.defaults))
            let calendar = CalendarStore(
                settings: settings, readsEvents: true, defaults: scratch.defaults,
                readAccess: { .granted }, read: { _, _ in })
            let panel = PalettePanel(
                rootView: Screens(quicklink: quicklink, snippet: snippet, command: command, event: event)
                    .environment(state).environment(index).environment(calendar))
            panel.paletteState = state
            panel.pasteboard = board
            self.panel = panel
        }

        /// Until the screen's own field has the keyboard and nothing is owed to it.
        private func settle() async throws {
            for _ in 0..<200 {
                try await turn()
                guard state.formReturn == nil, let editor = panel?.firstResponder as? NSTextView else { continue }
                let isSearch = (editor.delegate as AnyObject?) is Search.Field
                if isSearch != state.showsForm { return try await turn() }
            }
            Issue.record("the field never took the keyboard")
        }

        private func turn() async throws {
            panel?.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(5))
        }

        /// For what must not happen: long past the turns a paste takes above.
        private func wait() async throws {
            for _ in 0..<30 { try await turn() }
        }
    }

    /// The palette's own split: a search field on every screen but the forms.
    private struct Screens: View {
        let quicklink: QuicklinkEditorSession
        let snippet: SnippetEditorSession
        let command: CustomCommandEditorSession
        let event: EventEditorSession
        @Environment(PaletteState.self) private var state

        var body: some View {
            switch state.mode {
            case .quicklinkEditor:
                QuicklinkEditorView(editor: quicklink, openMenuCorner: nil, openInputMenu: { _, _, _ in })
            case .snippetEditor:
                SnippetEditorView(editor: snippet, openMenuCorner: nil, openInputMenu: { _, _, _ in })
            case .customCommandEditor:
                CustomCommandEditorView(
                    editor: command, openMenuCorner: nil, openInputMenu: { _, _, _ in },
                    chooseWorkingDirectory: {})
            case .eventEditor:
                EventEditorView(editor: event, openMenuCorner: nil, openInputMenu: { _, _, _ in })
            default:
                Search().id(state.mode)
            }
        }
    }

    private struct Search: NSViewRepresentable {
        func makeNSView(context: Context) -> Field { Field() }
        func updateNSView(_ view: Field, context: Context) {}

        final class Field: NSTextField, NSTextFieldDelegate {
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                delegate = self
                window?.makeFirstResponder(self)
            }
        }
    }
}
