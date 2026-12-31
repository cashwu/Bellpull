import Foundation
import Testing

@testable import Bellpull

extension PaletteSuite {
    @MainActor
    @Suite("Editor drafts")
    struct EditorDraftsTests {
        private let forms = Forms()
        private var drafts: EditorDrafts { forms.drafts }

        @Test("E2: a form left as it opened is no draft, however it was filled")
        func anUnchangedFormIsNoDraft() {
            let blank = newQuicklink()
            #expect(drafts.listed.isEmpty)
            blank.link = "https://a.com"
            #expect(sessions == [ObjectIdentifier(blank)])
            blank.link = ""
            blank.focusedField = .name
            #expect(drafts.listed.isEmpty)

            let seeded = drafts.openNew(SnippetEditorSession(name: "", text: "你好", keyword: ""))
            #expect(drafts.listed.isEmpty)
            seeded.name = "Greeting"
            #expect(sessions == [ObjectIdentifier(seeded)])
        }

        @Test("E3: every kind of form keeps its draft, the last opened first")
        func everyFormKeepsItsDraft() {
            let quicklink = newQuicklink()
            quicklink.link = "https://a.com"
            let snippet = newSnippet()
            snippet.text = "Body"
            let event = drafts.open(.eventEditor, itemID: nil) { EventEditorSession() }
            event.draft.chooseOffset(15)
            let command = drafts.open(.customCommandEditor, itemID: nil) {
                CustomCommandEditorSession(command: nil)
            }
            command.addArgument()

            let expected: [any EditorSession] = [command, event, snippet, quicklink]
            #expect(sessions == expected.map { ObjectIdentifier($0) })
            #expect(quicklink.link == "https://a.com")
            #expect(snippet.text == "Body")
            #expect(event.draft.startOffsetMinutes == 15)
            #expect(command.arguments.count == 1)
            #expect(
                drafts.listed.map(\.kindLabel)
                    == ["Create Custom Command", "Create Event", "Create Snippet", "Create Quicklink"])
        }

        @Test("R1: choosing the calendar an event form already shows is no change")
        func theDefaultCalendarIsNoChange() {
            let event = EventEditorSession(defaultCalendarID: "home")
            event.draft.calendarID = "home"
            #expect(!event.isModified)
            event.draft.calendarID = "work"
            #expect(event.isModified)
        }

        @Test("R4: a draft is named after its item, or Untitled")
        func aDraftNamesItself() throws {
            let command = CustomCommand(name: "Sleep", command: "pmset")
            let editor = drafts.open(.customCommandEditor, itemID: command.id.uuidString) {
                CustomCommandEditorSession(command: command)
            }
            editor.shellCommand = "pmset sleepnow"
            #expect(drafts.listed.map(\.title) == ["Sleep"])
            #expect(drafts.listed.map(\.kindLabel) == ["Edit Custom Command"])
            editor.name = "  "
            #expect(drafts.listed.map(\.title) == ["Untitled"])
        }

        @Test("E6: a new form resumes the latest new draft of its own kind")
        func aNewFormResumesTheLatestDraft() {
            let first = newSnippet()
            first.text = "First"
            let second = drafts.openNew(SnippetEditorSession(name: "", text: "Seed", keyword: ""))
            second.text = "Second"
            let link = newQuicklink()
            #expect(link.link.isEmpty)
            #expect(newSnippet() === second)
            drafts.show(EditorDraft(session: first))
            #expect(forms.shown == [ObjectIdentifier(first)])
            drafts.bringForward(first)
            #expect(newSnippet() === first)
        }

        @Test("E7: a form filled on opening leaves the older draft alone")
        func aFilledFormStartsItsOwnDraft() {
            let old = newSnippet()
            old.text = "Old"
            let seeded = drafts.openNew(SnippetEditorSession(name: "", text: "你好", keyword: ""))
            #expect(seeded.text == "你好")
            seeded.name = "Greeting"
            #expect(sessions == [ObjectIdentifier(seeded), ObjectIdentifier(old)])
            #expect(old.text == "Old")
        }

        @Test("E8: each item has at most one draft")
        func editingResumesTheItemsOwnDraft() {
            let (a, b) = (quicklink("A"), quicklink("B"))
            let draft = edit(a)
            draft.name = "Changed"
            #expect(edit(b).name == "B")
            #expect(edit(a) === draft)
            #expect(sessions == [ObjectIdentifier(draft)])
            #expect(newQuicklink() !== draft)
        }

        @Test("E9: a removed draft is neither listed, resumed nor held")
        func aRemovedDraftIsGone() {
            let draft = newQuicklink()
            draft.link = "https://a.com"
            #expect(drafts.held(draft) === draft)
            drafts.remove(draft)
            #expect(drafts.listed.isEmpty)
            #expect(drafts.held(draft) == nil)
            #expect(newQuicklink() !== draft)
        }

        @Test("R9: a save in progress is unlisted, resumed by its item and never by a new form")
        func aSavingFormWaitsForItsResult() {
            let item = quicklink("A")
            let editing = edit(item)
            editing.name = "Changed"
            editing.saveState = .saving
            #expect(drafts.listed.isEmpty)
            #expect(edit(item) === editing)

            let new = newSnippet()
            new.name = "New"
            new.saveState = .saving
            #expect(newSnippet() !== new)
            #expect(drafts.held(new) === new)
        }

        @Test("E31: an unchanged form whose save failed is a draft")
        func aFailedSaveIsADraft() {
            let seeded = drafts.openNew(SnippetEditorSession(name: "Greeting", text: "你好", keyword: ""))
            seeded.saveState = .failed("Disk full")
            #expect(sessions == [ObjectIdentifier(seeded)])
            #expect(newSnippet() === seeded)
            #expect(seeded.errorMessage == "Disk full")
        }

        @Test("E16: a feature switched off hides its drafts and brings them back")
        func aDisabledFeatureHidesItsDrafts() {
            newQuicklink().link = "https://a.com"
            let snippet = newSnippet()
            snippet.text = "Body"
            forms.offersQuicklinks = false
            #expect(sessions == [ObjectIdentifier(snippet)])
            forms.offersQuicklinks = true
            #expect(drafts.listed.count == 2)
        }

        private var sessions: [ObjectIdentifier] { drafts.listed.map { ObjectIdentifier($0.session) } }

        @discardableResult
        private func newQuicklink() -> QuicklinkEditorSession {
            drafts.open(.quicklinkEditor, itemID: nil) { QuicklinkEditorSession(quicklink: nil) }
        }

        private func newSnippet() -> SnippetEditorSession {
            drafts.open(.snippetEditor, itemID: nil) { SnippetEditorSession(record: nil) }
        }

        private func quicklink(_ name: String) -> Quicklink {
            Quicklink(name: name, link: "https://example.com")
        }

        private func edit(_ quicklink: Quicklink) -> QuicklinkEditorSession {
            drafts.open(.quicklinkEditor, itemID: quicklink.id.uuidString) {
                QuicklinkEditorSession(quicklink: quicklink)
            }
        }
    }

    @MainActor
    private final class Forms {
        var offersQuicklinks = true
        private(set) var shown: [ObjectIdentifier] = []
        private(set) lazy var drafts = EditorDrafts(
            quicklinks: .init(
                isOffered: { [unowned self] in offersQuicklinks }, show: { [unowned self] in note($0) }),
            snippets: .init(isOffered: { true }, show: { [unowned self] in note($0) }),
            events: .init(isOffered: { true }, show: { [unowned self] in note($0) }),
            customCommands: .init(isOffered: { true }, show: { [unowned self] in note($0) }))

        private func note(_ session: any EditorSession) { shown.append(ObjectIdentifier(session)) }
    }
}
