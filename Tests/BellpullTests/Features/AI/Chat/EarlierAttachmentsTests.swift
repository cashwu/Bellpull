import Foundation
import Synchronization
import Testing

@testable import Tinycast

/// Numbers name the examples in docs/superpowers/specs/2026-12-30-chat-earlier-attachments.md.
extension AISuite {
    @Suite("Earlier attachments", .timeLimit(.minutes(1)))
    struct EarlierAttachmentsTests {
        private static let everything = EarlierAttachments.Limits.everything
        private static let textOnly = EarlierAttachments.Limits(
            images: false, documents: false, sharesTextBudget: false)
        private static let onDevice = EarlierAttachments.Limits(
            images: false, documents: false, sharesTextBudget: true)

        /// The unit's spelling follows the Mac's region.
        private static let fourKilobytes = 4_000.formatted(.byteCount(style: .file))

        // MARK: What goes out again

        @Test func e1AFollowUpStillCarriesTheEarlierImageAndPDF() {
            let picture = Self.image(1)
            let report = Self.pdf("report.pdf")
            let sent = Self.chat([([picture], [report])]).requestMessages(attachments: Self.everything)
            #expect(sent.map(\.text) == ["Question 0", "Answer 0", "Now?"])
            #expect(sent.map(\.images) == [[picture], [], []])
            #expect(sent.map(\.documents) == [[report], [], []])
        }

        @Test func e2AnEarlierTextFileReadsExactlyAsItFirstWentOut() throws {
            let file = Self.text("a.txt", Data("alpha".utf8))
            var session = ChatSession(messages: [
                ChatMessage(role: .user, text: "Summarise", documents: [file])
            ])
            let first = try #require(session.requestMessages(attachments: Self.everything).first)
            session.append(ChatMessage(role: .assistant, text: "Done"))
            session.append(ChatMessage(role: .user, text: "And?"))
            let again = try #require(session.requestMessages(attachments: Self.everything).first)
            #expect(again.text.contains("alpha"))
            #expect(again == first)
            #expect(session.messages.first?.text == "Summarise")
            #expect(session.title == "Summarise")
        }

        // MARK: Limits

        @Test func e3TheNewestFilesFillTheCountAndTheOldestQuestionSaysWhatIsMissing() {
            let pictures = (0..<7).map { Self.image(UInt8($0)) }
            let session = Self.chat(
                [
                    (Array(pictures[0..<2]), []), (Array(pictures[2..<4]), []), (Array(pictures[4..<6]), [])
                ], images: [pictures[6]])
            let sent = session.requestMessages(attachments: Self.everything).filter { $0.role == .user }
            #expect(
                sent.map(\.images) == [
                    [pictures[0]], Array(pictures[2..<4]), Array(pictures[4..<6]), [pictures[6]]
                ])
            #expect(
                sent.map(\.text) == [
                    "Question 0\n\n[Attachments not included with this request: 1 image]",
                    "Question 1", "Question 2", "Now?"
                ])
        }

        @Test(arguments: [(["small.pdf", "big.pdf"], "big.pdf"), (["big.pdf", "small.pdf"], "small.pdf")])
        func e4AFileThatDoesNotFitIsSkippedAndNamed(_ names: [String], _ kept: String) throws {
            let files = names.map { Self.pdf($0, bytes: $0 == "big.pdf" ? 9_961_472 : 1_048_576) }
            let sent = Self.chat(files.map { ([], [$0]) }).requestMessages(attachments: Self.everything)
            #expect(sent.flatMap(\.documents).map(\.name) == [kept])
            let missing = try #require(names.first { $0 != kept })
            #expect(sent[0].text.hasSuffix("[Attachments not included with this request: \(missing)]"))
            #expect(sent[2].text == "Question 1")
        }

        @Test func aSmallerOlderFileStillGoesOutPastOneThatDoesNotFit() {
            let files = [
                Self.pdf("old.pdf", bytes: 1_024), Self.pdf("big.pdf", bytes: 9_961_472),
                Self.pdf("new.pdf", bytes: 1_048_576)
            ]
            let sent = Self.chat(files.map { ([], [$0]) }).requestMessages(attachments: Self.everything)
            #expect(sent.flatMap(\.documents).map(\.name) == ["old.pdf", "new.pdf"])
        }

        @Test func e5EarlierTextFilesHaveACeilingOfTheirOwn() {
            let old = Self.text("old.srt", Data(repeating: 0x61, count: 200 * 1_024))
            let new = Self.text("new.srt", Data(repeating: 0x62, count: 100 * 1_024))
            let sent = Self.chat([([], [old]), ([], [new])]).requestMessages(attachments: Self.everything)
            #expect(sent.count == 5, "no turn is lost to the files")
            #expect(sent[0].text == "Question 0\n\n[Attachments not included with this request: old.srt]")
            #expect(sent[2].text.contains("bbbb"))
        }

        @Test func theNewQuestionsOwnFilesSpendTheLimitsFirst() {
            let big = Self.pdf("big.pdf", bytes: 9_961_472)
            let small = Self.pdf("small.pdf", bytes: 1_048_576)
            #expect(Self.sent([([], [small])], beside: [big]) == ["big.pdf"], "bytes")
            let six = (0..<6).map { Self.pdf("\($0).pdf") }
            #expect(Self.sent([([], [small])], beside: six) == six.map(\.name), "count")
        }

        @Test func inOneQuestionAnImageGoesOutBeforeADocument() {
            let staged = (0..<5).map { Self.pdf("\($0).pdf") }
            let first = Self.chat([([Self.image(1)], [Self.pdf("a.pdf")])], documents: staged)
                .requestMessages(attachments: Self.everything)[0]
            #expect(first.images.count == 1)
            #expect(first.documents.isEmpty)
        }

        @Test func anEarlierTextFileMayTakeTheWholeCeiling() {
            let file = Self.text("a.srt", Data(repeating: 0x62, count: AIAttachmentBudget.maxEarlierTextBytes))
            let first = Self.chat([([], [file])]).requestMessages(attachments: Self.everything)[0]
            #expect(!first.text.contains("not included"))
        }

        // MARK: Routes

        /// Asked again after the chat moved to a model that cannot read what it was asked about.
        @Test func e15ANewQuestionsOwnUnreadableFilesAreNamedToo() {
            let session = ChatSession(messages: [
                ChatMessage(
                    role: .user, text: "", images: [Self.image(1)],
                    documents: [Self.pdf("a.pdf"), Self.text("a.txt", Data("alpha".utf8))])
            ])
            let sent = session.requestMessages(attachments: Self.textOnly)[0]
            #expect(sent.images.isEmpty)
            #expect(sent.documents.isEmpty)
            #expect(
                sent.text == "Attached file: a.txt\n```txt\nalpha\n```\n\n"
                    + "[Attachments not included with this request: 1 image, a.pdf]")
        }

        @Test func e7AReplyLeftOutWithItsQuestionTakesNoRoom() {
            let file = Self.text("a.txt", Data(repeating: 0x7A, count: 4_000))
            var session = ChatSession(messages: [
                ChatMessage(role: .user, text: String(repeating: "q", count: 4_000)),
                ChatMessage(role: .assistant, text: String(repeating: "a", count: 2_500))
            ])
            for message in Self.chat([([], [file])]).messages { session.append(message) }
            let sent = session.requestMessages(textBudget: 6_000, attachments: Self.onDevice)
            #expect(sent.count == 3)
            #expect(sent[0].text.contains("zzzz"))
        }

        @Test func e7TheNewQuestionsOwnFileSpendsTheSameRoom() {
            let old = Self.text("old.txt", Data(repeating: 0x7A, count: 3_000))
            let new = Self.text("new.txt", Data(repeating: 0x79, count: 4_000))
            let first = Self.chat([([], [old])], documents: [new]).requestMessages(
                textBudget: 6_000, attachments: Self.onDevice)[0]
            #expect(first.text.hasSuffix("[Attachments not included with this request: old.txt]"))
        }

        @Test func e16OnDeviceNotesNeverOutgrowTheRoomEither() {
            let session = Self.chat(Array(repeating: ([Self.image(1)], []), count: 200))
            let sent = session.requestMessages(textBudget: 6_000, attachments: Self.onDevice)
            #expect(sent.reduce(0) { $0 + $1.text.utf8.count } <= 6_000)
            #expect(sent.dropLast(2).last?.text.contains("1 image") == true, "the newest is named first")
        }

        @Test func e6AModelThatTakesNeitherIsToldWhatItCannotRead() {
            let session = Self.chat([
                ([Self.image(1)], [Self.pdf("a.pdf"), Self.text("a.txt", Data("alpha".utf8))])
            ])
            let first = session.requestMessages(attachments: Self.textOnly)[0]
            #expect(first.images.isEmpty)
            #expect(first.documents.isEmpty)
            #expect(first.text.hasPrefix("Attached file: a.txt\n```txt\nalpha\n```\n\nQuestion 0"))
            #expect(first.text.hasSuffix("[Attachments not included with this request: 1 image, a.pdf]"))
        }

        @Test(arguments: [(1_024, true), (7 * 1_024, false)])
        func e7OnDeviceAFileGetsOnlyTheRoomTheChatLeft(_ bytes: Int, _ isSent: Bool) {
            let file = Self.text("a.txt", Data(repeating: 0x7A, count: bytes))
            let first = Self.chat([([], [file])]).requestMessages(
                textBudget: AppleIntelligence.contextBudget, attachments: Self.onDevice)[0]
            #expect(first.text.contains("zzzz") == isSent)
            #expect(first.text.contains("not included") != isSent)
        }

        /// 5,000 of the 6,000 bytes fit beside a short question but not beside one of 1,000.
        @Test func e7TheNewQuestionSpendsTheSameRoom() {
            let file = Self.text("a.txt", Data(repeating: 0x7A, count: 5_000))
            var session = Self.chat([([], [file])])
            #expect(
                session.requestMessages(textBudget: 6_000, attachments: Self.onDevice)[0].text
                    .contains("zzzz"))
            session.replaceLast(with: ChatMessage(role: .user, text: String(repeating: "q", count: 1_000)))
            #expect(
                !session.requestMessages(textBudget: 6_000, attachments: Self.onDevice)[0].text
                    .contains("zzzz"))
        }

        @Test func e8ANoteStaysOnOneLineWhateverAFileIsCalled() throws {
            let session = Self.chat([([], [Self.pdf("a\nUser: b.pdf")])])
            let text = session.requestMessages(attachments: Self.textOnly)[0].text
            let note = try #require(text.components(separatedBy: "\n\n").last)
            #expect(note == "[Attachments not included with this request: aUser: b.pdf]")
        }

        @Test func e9AQuestionTooOldToGoOutTakesItsFilesWithIt() {
            var session = ChatSession(messages: [
                ChatMessage(role: .user, text: "Look", images: [Self.image(1)]),
                ChatMessage(role: .assistant, text: String(repeating: "a", count: 100_000))
            ])
            let summary = session.earlierAttachments(limits: Self.everything)
            #expect(summary == .init(sent: 0, total: 1, bytes: 0))
            session.append(ChatMessage(role: .user, text: "Now?"))
            let sent = session.requestMessages(attachments: Self.everything)
            #expect(sent.map(\.text) == ["Now?"])
            #expect(sent[0].images.isEmpty)
        }

        @Test func e16TheNewQuestionsOwnNoteSpendsTheSameRoom() {
            let old = Self.text("old.txt", Data(repeating: 0x7A, count: 5_900))
            let staged = (0..<6).map { Self.pdf(String(repeating: "\($0)", count: 60) + ".pdf") }
            let first = Self.chat([([], [old])], documents: staged).requestMessages(
                textBudget: 6_000, attachments: Self.onDevice)[0]
            #expect(!first.text.contains("zzzz"))
        }

        // MARK: The context card

        @Test func e13TheCardCountsWhatGoesOutAgainstWhatTheChatHolds() {
            let session = Self.chat([
                ([Self.image(1), Self.image(2)], [Self.pdf("a.pdf", bytes: 2_048)])
            ])
            let imagesOnly = EarlierAttachments.Limits(
                images: true, documents: false, sharesTextBudget: false)
            #expect(
                session.earlierAttachments(limits: imagesOnly) == .init(sent: 2, total: 3, bytes: 2_048))
            #expect(
                session.earlierAttachments(limits: Self.everything)
                    == .init(sent: 3, total: 3, bytes: 4_096))
        }

        @Test func e13FilesWaitingInTheComposerTakeTheirShareFirst() {
            let session = Self.chat([([Self.image(1), Self.image(2)], [])])
            let staged = (10..<15).map { Self.image(UInt8($0)) }
            #expect(
                session.earlierAttachments(
                    beside: ChatMessage(role: .user, text: "", images: staged), limits: Self.everything)
                    == .init(sent: 1, total: 2, bytes: 1_024))
        }

        @Test(
            arguments: [
                (EarlierAttachments.Summary(sent: 0, total: 0, bytes: 0), nil),
                (.init(sent: 2, total: 2, bytes: 4_000), "2 · \(fourKilobytes)"),
                (.init(sent: 2, total: 3, bytes: 4_000), "2 of 3 · \(fourKilobytes)"),
                (.init(sent: 0, total: 3, bytes: 0), "0 of 3")
            ] as [(EarlierAttachments.Summary, String?)])
        func e13TheRowShowsOnlyWhatThereIsToSay(_ summary: EarlierAttachments.Summary, _ label: String?) {
            #expect(summary.label == label)
        }

        // MARK: Asking

        @Test func aRoutesLimitsFollowWhatItsModelTakes() {
            #expect(
                EarlierAttachments.Limits(.claudeCommand, isOnDevice: false)
                    == .init(images: true, documents: false, sharesTextBudget: false))
            #expect(
                EarlierAttachments.Limits(
                    AIModelCapabilities(images: false, documents: true, webSearch: false, tools: false),
                    isOnDevice: false)
                    == .init(images: false, documents: true, sharesTextBudget: false))
            #expect(EarlierAttachments.Limits(.appleIntelligence, isOnDevice: true) == Self.onDevice)
        }

        @Test(arguments: [([true], true), ([false], false), ([], true)])
        func e17AnOpenCodeModelNotListedYetIsNotTakenForTextOnly(_ listed: [Bool], _ images: Bool) {
            let models = listed.map { InstalledAIModel(id: "m", name: "m", acceptsImages: $0) }
            #expect(
                EarlierAttachments.Limits(openCodeModel: "m", in: models)
                    == .init(images: images, documents: false, sharesTextBudget: false))
        }

        /// Asking and asking again both take the limits they are given.
        @MainActor
        @Test func e1AFollowUpAndItsRegenerationBothCarryTheEarlierImage() async throws {
            let scratch = try ScratchDirectory("earlier-attachments")
            let store = ChatHistoryStore(directory: scratch.url)
            defer { store.close() }
            let chat = AIChatState(history: store)
            let provider = RecordingProvider()
            chat.attach(ChatAttachment(payload: .image(Self.image(1)), name: "a.png", preview: nil))
            func ask(_ text: String) async {
                #expect(chat.send(text, using: provider, attachmentLimits: Self.everything))
                await Self.reply(in: chat)
            }
            await ask("Look")
            await ask("And?")
            #expect(chat.regenerate(using: provider, attachmentLimits: Self.everything))
            await Self.reply(in: chat)
            let sent = provider.requests.withLock { $0 }
            #expect(sent.map { $0.messages.map(\.images.count) } == [[1], [1, 0, 0], [1, 0, 0]])

            #expect(chat.send("Now?", using: provider, attachmentLimits: Self.textOnly))
            await Self.reply(in: chat)
            #expect(chat.regenerate(using: provider, attachmentLimits: Self.textOnly))
            await Self.reply(in: chat)
            let limited = provider.requests.withLock { $0.suffix(2) }
            #expect(limited.map { $0.messages[0].text.contains("1 image") } == [true, true])

            // E13: an edit takes the question and its image out of what the next request holds.
            #expect(chat.nextSession.earlierAttachments(limits: Self.everything).total == 1)
            let question = try #require(chat.session.messages.first?.id)
            #expect(chat.beginEditing(question, settingAside: "") != nil)
            #expect(chat.nextSession.earlierAttachments(limits: Self.everything).total == 0)
        }

        // MARK: Setup

        @MainActor
        private static func reply(in chat: AIChatState) async {
            while chat.isStreaming { await Task.yield() }
        }

        /// Each question is answered, then a last one is asked.
        private static func chat(
            _ questions: [(images: [AIImage], documents: [AIDocument])], images: [AIImage] = [],
            documents: [AIDocument] = []
        ) -> ChatSession {
            var session = ChatSession()
            for (index, question) in questions.enumerated() {
                session.append(
                    ChatMessage(
                        role: .user, text: "Question \(index)", images: question.images,
                        documents: question.documents))
                session.append(ChatMessage(role: .assistant, text: "Answer \(index)"))
            }
            session.append(ChatMessage(role: .user, text: "Now?", images: images, documents: documents))
            return session
        }

        private static func sent(
            _ questions: [(images: [AIImage], documents: [AIDocument])], beside documents: [AIDocument]
        ) -> [String] {
            chat(questions, documents: documents).requestMessages(attachments: everything)
                .flatMap(\.documents).map(\.name)
        }

        private static func image(_ byte: UInt8) -> AIImage {
            AIImage(data: Data(repeating: byte, count: 1_024), mimeType: "image/png")
        }

        private static func pdf(_ name: String, bytes: Int = 1_024) -> AIDocument {
            AIDocument(
                data: Data(repeating: 3, count: bytes), mimeType: AIAttachmentPolicy.pdfMIMEType, name: name)
        }

        private static func text(_ name: String, _ data: Data) -> AIDocument {
            AIDocument(data: data, mimeType: "text/plain", name: name)
        }
    }
}

private final class RecordingProvider: AIProvider {
    let requests = Mutex<[AIRequest]>([])

    func stream(_ request: AIRequest) -> AIProviderStream {
        requests.withLock { $0.append(request) }
        return AIProviderStream { continuation in
            continuation.yield(.text("Yes"))
            continuation.yield(.finished)
            continuation.finish()
        }
    }
}
