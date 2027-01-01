import Foundation
import Testing

@testable import Bellpull

extension AISuite {
    /// Something found in a list, taken to a chat. The example numbers are the design's.
    @MainActor
    @Suite("Ask AI About Content", .timeLimit(.minutes(1)))
    struct ChatContentTests {
        private typealias Chat = AISuite.AIChatTests
        private static let clip = ChatContent.clip(
            ClipboardItem(
                id: UUID(), kind: .text, text: "sky", imagePath: nil, createdAt: .distantPast,
                sourceBundleID: nil, pinnedAt: nil))
        private static let picture = ChatContent.screenshot(
            ScreenshotImage(url: URL(filePath: "/a.png"), createdAt: .distantPast, modifiedAt: .distantPast))

        private static func started(_ chat: AIChatState) async {
            chat.send("Hello", using: Chat.ScriptedProvider(rounds: [[.text("Hi"), .finished]]))
            await Chat.settled(chat)
        }

        // MARK: Ask AI

        @Test("E1: it waits in an empty chat over the list it came from, and nothing is sent")
        func itIsAttachedAndNotSent() async throws {
            let desk = try Desk()
            desk.open(.clipboard)
            await desk.coordinator.ask(Self.clip)?.value
            #expect(desk.names == ["sky"])
            #expect(desk.palette.mode == .ai)
            #expect(desk.palette.query.isEmpty)
            #expect(desk.quickAI.session.messages.isEmpty)
            #expect(desk.refusals.isEmpty)
            #expect(desk.palette.pop())
            #expect(desk.palette.mode == .clipboard)
        }

        @Test("E3: a note's list is not in the palette, which opens for the chat")
        func aNoteOpensThePalette() async throws {
            let desk = try Desk()
            await desk.coordinator.ask(.note(NoteID(rawValue: "Plan.md")))?.value
            #expect(desk.names == ["sky"])
            #expect(desk.palette.isVisible)
            #expect(desk.palette.mode == .ai)
        }

        @Test("E5: a chat with messages is left in history, and the new one has only what was found")
        func aStartedChatIsLeft() async throws {
            let desk = try Desk()
            await Self.started(desk.quickAI)
            let earlier = desk.quickAI.session.id
            desk.quickAI.attach(Chat.image(1))
            desk.openOverQuickAI(.clipboard, line: "abc")
            await desk.coordinator.ask(Self.clip)?.value
            #expect(desk.names == ["sky"])
            #expect(desk.quickAI.session.messages.isEmpty)
            #expect(desk.palette.query.isEmpty)
            #expect(desk.history.conversations.map(\.id) == [earlier])
        }

        @Test("E5: an empty chat keeps its files and the typed line, and drops its preset")
        func anEmptyChatIsUsed() async throws {
            let desk = try Desk()
            desk.quickAI.usePreset(ChatPreset(name: "Comic", instructions: "Draw."))
            desk.quickAI.attach(Chat.image(1))
            desk.openOverQuickAI(.clipboard, line: "abc")
            await desk.coordinator.ask(Self.clip)?.value
            #expect(desk.quickAI.pendingAttachments.count == 2)
            #expect(desk.palette.query == "abc")
            #expect(desk.quickAI.session.preset == nil)
        }

        @Test("R2: a full chat opens and says so")
        func aFullChatOpens() async throws {
            let desk = try Desk()
            for index in 0..<AIAttachmentBudget.maxCount { desk.quickAI.attach(Chat.image(UInt8(index))) }
            desk.open(.clipboard)
            await desk.coordinator.ask(Self.clip)?.value
            #expect(desk.palette.mode == .ai)
            #expect(desk.refusals == [.count])
        }

        @Test("E6, E7: what cannot be read is explained where it was found, and the chat is untouched")
        func aRefusalStaysOnTheList() async throws {
            let desk = try Desk(.failed(.fileMissing))
            desk.quickAI.usePreset(ChatPreset(name: "Comic", instructions: "Draw."))
            desk.open(.clipboard)
            await desk.coordinator.ask(Self.clip)?.value
            #expect(desk.refusals == [.fileMissing])
            #expect(desk.palette.mode == .clipboard)
            #expect(desk.quickAI.session.preset != nil)
            #expect(desk.quickAI.pendingAttachments.isEmpty)
        }

        @Test("E8: a new chat's model that cannot read it says so before anything is read")
        func anUnreadableKindIsRefused() async throws {
            let desk = try Desk()
            desk.unreadable = [.image: [nil], .pdf: [nil]]
            desk.open(.screenshots)
            await desk.coordinator.ask(Self.picture)?.value
            let pdf = ChatContent.clip(
                ClipboardItem(
                    id: UUID(), kind: .file, text: "/a.pdf", imagePath: nil, createdAt: .distantPast,
                    sourceBundleID: nil, pinnedAt: nil))
            await desk.coordinator.ask(pdf)?.value
            #expect(desk.refusals == [.imagesUnsupported, .documentsUnsupported])
            #expect(desk.reads == 0)
            #expect(desk.palette.mode == .screenshots)
            await desk.coordinator.ask(Self.clip)?.value
            #expect(desk.palette.mode == .ai)
        }

        @Test("E8: pictures and PDFs are each up to the model, and text never is")
        func whatAModelTakes() {
            let pictures = EarlierAttachments.Limits(images: true, documents: false, sharesTextBudget: false)
            let documents = EarlierAttachments.Limits(images: false, documents: true, sharesTextBudget: false)
            #expect([.image, .pdf, .text].map(pictures.takes) == [true, false, true])
            #expect([.image, .pdf, .text].map(documents.takes) == [false, true, true])
        }

        @Test("R7: the model of a chat that is left behind does not matter")
        func theNewChatsModelDecides() async throws {
            let desk = try Desk()
            desk.unreadable = [.image: [.appleIntelligence]]
            desk.quickAI.setModel(.appleIntelligence)
            await Self.started(desk.quickAI)
            desk.open(.screenshots)
            await desk.coordinator.ask(Self.picture)?.value
            #expect(desk.refusals.isEmpty)
            #expect(desk.names == ["sky"])
        }

        // MARK: A pick

        @Test("E9: what is chosen for Quick AI joins its chat, and the typed line is there afterwards")
        func aPickForQuickAI() async throws {
            let desk = try Desk()
            await Self.started(desk.quickAI)
            desk.openQuickAI(line: "abc")
            desk.coordinator.pick(from: .clipboard, for: desk.quickAI)
            #expect(desk.palette.mode == .clipboard)
            #expect(desk.palette.chatPick != nil)
            await desk.coordinator.attach(Self.clip)?.value
            #expect(desk.names == ["sky"])
            #expect(!desk.quickAI.session.messages.isEmpty)
            #expect(desk.palette.mode == .ai)
            #expect(desk.palette.query == "abc")
            #expect(desk.coordinator.attach(Self.clip) == nil, "the pick is over")
        }

        @Test("E9: going back attaches nothing, and nothing chosen later does either")
        func goingBackEndsThePick() async throws {
            let desk = try Desk()
            desk.openQuickAI(line: "abc")
            desk.coordinator.pick(from: .clipboard, for: desk.quickAI)
            #expect(desk.palette.endChatPick())
            #expect(desk.palette.query == "abc")
            await desk.coordinator.attach(Self.clip)?.value
            #expect(desk.names.isEmpty)
        }

        @Test("E10: what is chosen for the AI Chat window closes the palette and leaves Quick AI alone")
        func aPickForTheWindow() async throws {
            let desk = try Desk()
            desk.coordinator.pick(from: .screenshots, for: desk.chats.window)
            #expect(desk.palette.mode == .screenshots)
            await desk.coordinator.attach(Self.picture)?.value
            #expect(desk.chats.window.pendingAttachments.map(\.name) == ["sky"])
            #expect(desk.names.isEmpty)
            #expect(!desk.palette.isVisible)
        }

        @Test("R7: a choice that cannot be attached stays in the list for another")
        func aRefusedChoiceKeepsPicking() async throws {
            let desk = try Desk(.failed(.contentTooLong(limit: 1)))
            desk.openQuickAI(line: "")
            desk.coordinator.pick(from: .clipboard, for: desk.quickAI)
            await desk.coordinator.attach(Self.clip)?.value
            #expect(desk.refusals == [.contentTooLong(limit: 1)])
            #expect(desk.palette.chatPick != nil)
            desk.outcome = Desk.sky
            await desk.coordinator.attach(Self.clip)?.value
            #expect(desk.names == ["sky"])
        }

        @Test("E8: a pick goes by the model of the chat it is for")
        func aPickUsesItsChatsModel() async throws {
            let desk = try Desk()
            desk.unreadable = [.image: [.appleIntelligence]]
            desk.chats.window.setModel(.appleIntelligence)
            desk.coordinator.pick(from: .screenshots, for: desk.chats.window)
            await desk.coordinator.attach(Self.picture)?.value
            #expect(desk.refusals == [.imagesUnsupported])
            #expect(desk.chats.window.pendingAttachments.isEmpty)
            #expect(desk.palette.chatPick != nil)
        }

        @Test("E16: a chat no longer where the pick began gets nothing, and neither does its successor")
        func aReplacedChatGetsNothing() async throws {
            let desk = try Desk()
            let first = desk.chats.window
            await Self.started(first)
            desk.coordinator.pick(from: .clipboard, for: first)
            desk.chats.newWindowChat()
            #expect(desk.chats.window !== first)
            await desk.coordinator.attach(Self.clip)?.value
            #expect(first.pendingAttachments.isEmpty)
            #expect(desk.chats.window.pendingAttachments.isEmpty)
            #expect(desk.refusals == [.chatChanged])
            #expect(desk.palette.chatPick == nil)
        }

        @Test("E16: a chat emptied or moved in place meanwhile gets nothing either", arguments: [true, false])
        func aChatChangedInPlaceGetsNothing(_ moves: Bool) async throws {
            let desk = try Desk()
            let chat = moves ? desk.quickAI : desk.chats.window
            await Self.started(chat)
            if moves { desk.openQuickAI(line: "") }
            desk.coordinator.pick(from: .clipboard, for: chat)
            if moves { desk.chats.continueQuickAIInWindow() } else { desk.chats.delete(id: chat.session.id) }
            await desk.coordinator.attach(Self.clip)?.value
            #expect(desk.chats.window.pendingAttachments.isEmpty)
            #expect(desk.names.isEmpty)
            #expect(desk.refusals == [.chatChanged])
            #expect(desk.palette.chatPick == nil)
        }

        @Test("R7: a choice for a full chat is explained over the list, which stays")
        func aFullChatKeepsPicking() async throws {
            let desk = try Desk()
            desk.openQuickAI(line: "")
            for index in 0..<AIAttachmentBudget.maxCount { desk.quickAI.attach(Chat.image(UInt8(index))) }
            desk.coordinator.pick(from: .clipboard, for: desk.quickAI)
            await desk.coordinator.attach(Self.clip)?.value
            #expect(desk.refusals == [.count])
            #expect(desk.palette.mode == .clipboard)
            #expect(desk.palette.chatPick != nil)
        }

        // MARK: Meanwhile

        @Test("E15: back on the list, what was asked about before leaving it is still dropped")
        func comingBackDropsIt() async throws {
            for leave: (Desk) -> Void in [
                {
                    $0.palette.noteVisible(false)
                    $0.open(.clipboard)
                },
                {
                    $0.palette.noteVisible(false)
                    $0.palette.noteVisible(true)
                },
                {
                    $0.palette.push(mode: .emoji)
                    _ = $0.palette.pop()
                }
            ] {
                let desk = try Desk()
                desk.open(.clipboard)
                desk.onRead = { leave(desk) }
                await desk.coordinator.ask(Self.clip)?.value
                #expect(desk.names.isEmpty)
                #expect(desk.palette.mode == .clipboard)
            }
        }

        @Test("R8: a read left behind does not hold up the next one, nor end its turn")
        func anAbandonedReadGivesWay() async throws {
            let desk = try Desk()
            desk.open(.clipboard)
            var second: Task<Void, Never>?
            var third: Task<Void, Never>?
            desk.onRead = {
                desk.onRead = {}
                desk.palette.noteVisible(false)
                desk.open(.screenshots)
                second = desk.coordinator.ask(Self.picture)
            }
            let first = desk.coordinator.ask(Self.clip)
            desk.onLeaveRead = {
                guard second != nil, third == nil else { return }
                third = desk.coordinator.ask(Self.picture)
            }
            await first?.value
            #expect(second != nil)
            await second?.value
            #expect(third == nil, "the second was still being read")
            #expect(desk.names == ["sky"])
        }

        @Test("E15: a second press while the first is read attaches once", arguments: [true, false])
        func aSecondPressIsIgnored(_ picks: Bool) async throws {
            let desk = try Desk()
            desk.openQuickAI(line: "")
            if picks {
                desk.coordinator.pick(from: .clipboard, for: desk.quickAI)
            } else {
                desk.palette.push(mode: .clipboard)
            }
            let act = { picks ? desk.coordinator.attach(Self.clip) : desk.coordinator.ask(Self.clip) }
            var second: Task<Void, Never>?
            desk.onRead = { second = act() }
            let first = act()
            await first?.value
            #expect(first != nil)
            #expect(second == nil)
            #expect(desk.names == ["sky"])
        }

        @Test(
            "E15: AI turned off, the palette closed or another screen opened meanwhile attaches nothing",
            arguments: Change.allCases, [true, false])
        private func aChangeMeanwhileDropsIt(_ change: Change, _ picks: Bool) async throws {
            let desk = try Desk()
            desk.openQuickAI(line: "")
            if picks {
                desk.coordinator.pick(from: .clipboard, for: desk.quickAI)
            } else {
                desk.palette.push(mode: .clipboard)
            }
            var left: PaletteMode?
            desk.onRead = {
                switch change {
                case .disabled: desk.isEnabled = false
                case .closed: desk.palette.noteVisible(false)
                case .left: desk.palette.push(mode: .emoji)
                }
                left = desk.palette.mode
            }
            await (picks ? desk.coordinator.attach(Self.clip) : desk.coordinator.ask(Self.clip))?.value
            #expect(desk.reads == 1)
            #expect(desk.names.isEmpty)
            #expect(desk.palette.mode == left)
            #expect(desk.refusals.isEmpty)
        }

        @Test("R1, R3: with AI off nothing is asked about, picked or attached")
        func nothingWithoutAI() throws {
            let desk = try Desk()
            desk.isEnabled = false
            desk.coordinator.pick(from: .clipboard, for: desk.quickAI)
            #expect(desk.palette.chatPick == nil)
            #expect(desk.coordinator.ask(Self.clip) == nil)
        }

        @Test("E13: a feature that is off is not among the sources, and the others keep their order")
        func sourcesFollowTheirFeatures() throws {
            let preferences = try ScratchDefaults("chat-content")
            let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
            (settings.clipboardEnabled, settings.notesEnabled, settings.screenshotsEnabled) = (
                true, true, true
            )
            #expect(ChatContentSource.available(in: settings) == [.clipboard, .notes, .screenshots])
            settings.notesEnabled = false
            #expect(ChatContentSource.available(in: settings) == [.clipboard, .screenshots])
            settings.clipboardEnabled = false
            settings.screenshotsEnabled = false
            #expect(ChatContentSource.available(in: settings).isEmpty)
        }

        @Test("R8: a reader that is given up attaches nothing")
        func givingUpAttachesNothing() async throws {
            let desk = try Desk()
            var asking: Task<Void, Never>?
            desk.onRead = { asking?.cancel() }
            asking = desk.coordinator.ask(.note(NoteID(rawValue: "Plan.md")))
            await asking?.value
            #expect(desk.reads == 1)
            #expect(desk.names.isEmpty)
            #expect(!desk.palette.isVisible)
        }

        // MARK: Support

        private enum Change: CaseIterable { case disabled, closed, left }

        /// The real palette state and chats, with only the reading stood in for.
        @MainActor
        private final class Desk {
            static let sky = ChatAttachmentReader.Outcome.staged(
                .init(
                    payload: .document(
                        AIDocument(data: Data("sky".utf8), mimeType: "text/plain", name: "sky")),
                    name: "sky", preview: nil))

            private let scratch: Chat.ChatScratch
            let chats: AIChatSurfacesState
            let palette = PaletteState()
            var isEnabled = true
            var outcome: ChatAttachmentReader.Outcome
            /// The models that cannot read a kind; nil is the default model.
            var unreadable: [AIAttachmentPolicy.Kind: [AIModelSelection?]] = [:]
            var onRead: () -> Void = {}
            /// Once a read has ended and its request has had its turn.
            var onLeaveRead: () -> Void = {}
            private(set) var reads = 0
            private(set) var refusals: [ChatAttachmentRefusal] = []
            private(set) var coordinator: ChatContentCoordinator!

            var quickAI: AIChatState { chats.quickAI }
            var history: ChatHistoryStore { scratch.store }
            var names: [String] { quickAI.pendingAttachments.map(\.name) }

            init(_ outcome: ChatAttachmentReader.Outcome = Desk.sky) throws {
                self.outcome = outcome
                scratch = try Chat.ChatScratch()
                chats = AIChatSurfacesState(history: scratch.store)
                coordinator = ChatContentCoordinator(
                    chats: chats,
                    read: { [unowned self] _ in
                        reads += 1
                        let count = reads
                        onRead()
                        // The later read ends last, so the earlier one's end cannot free its turn.
                        if count > 1 { for _ in 0..<20 { await Task.yield() }; onLeaveRead() }
                        return self.outcome
                    },
                    host: ChatContentCoordinator.Host(
                        isEnabled: { [unowned self] in isEnabled },
                        mayRead: { [unowned self] in !(unreadable[$0] ?? []).contains($1) },
                        screenVisit: { [palette] in palette.isVisible ? palette.screenVisit : nil },
                        currentPick: { [palette] in palette.chatPick },
                        typedLine: { [palette] in palette.query(of: .ai) },
                        show: { [unowned self] in openQuickAI(line: $0) },
                        openPicker: { [unowned self] in
                            go(to: $0 == .screenshots ? .screenshots : .clipboard)
                            return palette.beginChatPick()
                        },
                        closePicker: { [palette] toQuickAI in
                            if toQuickAI { palette.endChatPick() } else { palette.noteVisible(false) }
                        },
                        refuse: { [unowned self] in refusals.append($0) }))
            }

            /// As the palette's coordinator navigates: over what is showing, or afresh.
            private func go(to mode: PaletteMode) {
                if palette.isVisible { palette.push(mode: mode) } else { palette.prepare(mode: mode) }
                palette.noteVisible(true)
            }

            func open(_ mode: PaletteMode) { go(to: mode) }

            func openQuickAI(line: String) {
                go(to: .ai)
                palette.query = line
            }

            func openOverQuickAI(_ mode: PaletteMode, line: String) {
                openQuickAI(line: line)
                go(to: mode)
            }
        }
    }
}
