import AppKit
import Testing

@testable import Bellpull

extension SnippetsTests {
    @Test(
        arguments: [
            ("!si", NSRange(location: 3, length: 0), "!sig", 4, TextReplacementPolicy.KeywordState.pending),
            ("Regards, !si", NSRange(location: 12, length: 0), "!sig", 4, .rejected),
            (
                "Regards, !sig", NSRange(location: 13, length: 0), "!sig", 4,
                .matched(NSRange(location: 9, length: 4))
            ),
            ("Regards, !xyz", NSRange(location: 13, length: 0), "!sig", 4, .rejected),
            ("wrap me", NSRange(location: 0, length: 7), nil, 0, .matched(NSRange(location: 0, length: 7)))
        ] as [(String, NSRange, String?, Int, TextReplacementPolicy.KeywordState)])
    func editorResolvesTheReplacementRange(
        _ text: String, _ selection: NSRange, _ keyword: String?, _ length: Int,
        _ expected: TextReplacementPolicy.KeywordState
    ) {
        let field = ComposerTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 120))
        field.string = text
        field.setSelectedRange(selection)

        #expect(field.keywordReplacementState(expectedKeyword: keyword, keywordLength: length) == expected)
    }

    @Test(
        arguments: [
            (
                "Regards, !sig", NSRange(location: 9, length: 4), "Ada Lovelace", nil,
                "Regards, Ada Lovelace", 21
            ),
            ("wrap me", NSRange(location: 0, length: 7), "<b></b>", 4, "<b></b>", 3)
        ] as [(String, NSRange, String, Int?, String, Int)])
    func editorReplacesTheRangeAndHonorsTheTemplateCaret(
        _ text: String, _ range: NSRange, _ insertion: String, _ offset: Int?, _ expected: String,
        _ caret: Int
    ) {
        let field = ComposerTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 120))
        field.string = text
        field.setSelectedRange(NSRange(location: NSMaxRange(range), length: 0))

        field.inject(InjectedText(insertion, cursorOffsetFromEnd: offset), over: range)

        #expect(field.string == expected)
        #expect(field.selectedRange() == NSRange(location: caret, length: 0))
    }

    @Test func injectedCaretPrefixCountsUTF16Units() {
        #expect(InjectedText("🇳🇱 done", cursorOffsetFromEnd: 5).caretPrefixLength == 4)
    }

    @Test func interactiveDeliveriesStayInEnqueueOrderUntilTheQueueDrains() async {
        let queue = DeliveryQueue()
        let gate = AsyncStream<Void>.makeStream()
        let started = AsyncStream<Void>.makeStream()
        var order: [String] = []
        queue.enqueue(isAutomatic: false) {
            order.append("first-start")
            started.continuation.finish()
            var iterator = gate.stream.makeAsyncIterator()
            _ = await iterator.next()
            order.append("first-end")
        }
        queue.enqueue(isAutomatic: false) { order.append("second") }

        var start = started.stream.makeAsyncIterator()
        _ = await start.next()
        #expect(order == ["first-start"])
        gate.continuation.finish()
        await queue.drain()

        #expect(order == ["first-start", "first-end", "second"])
        #expect(queue.isIdle)
    }

    @Test func cancelingAnAutomaticDeliveryPreventsItsQueuedAction() async {
        let queue = DeliveryQueue()
        let gate = AsyncStream<Void>.makeStream()
        queue.enqueue(isAutomatic: false) {
            var iterator = gate.stream.makeAsyncIterator()
            _ = await iterator.next()
        }
        var delivered = false
        queue.enqueue(isAutomatic: true) { delivered = true }

        queue.cancelAutomatic()
        gate.continuation.finish()
        await queue.drain()

        #expect(!delivered)
    }

    @Test(arguments: [true, false])
    func deliveryReportsExactlyOneOutcome(_ confirmed: Bool) {
        var delivered = 0
        var failed = 0
        let completion = DeliveryCompletion(onDelivered: { delivered += 1 }, onFailed: { failed += 1 })

        if confirmed {
            completion.confirm()
            completion.confirm()
            completion.settle()
        } else {
            completion.settle()
            completion.settle()
            completion.confirm()
        }

        #expect(completion.isConfirmed == confirmed)
        #expect(delivered == (confirmed ? 1 : 0))
        #expect(failed == (confirmed ? 0 : 1))
    }

    @Test(arguments: [(AccessibilityReplacement.unavailable, true), (.rejected, false)])
    func accessibilityReplacementControlsWhetherEventsMayRun(
        _ outcome: AccessibilityReplacement, _ fallsBack: Bool
    ) {
        #expect(outcome.fallsBackToEvents == fallsBack)
    }

    @Test(arguments: [
        ("!tcaxprob", NSRange(location: 9, length: 0), TextReplacementPolicy.KeywordState.pending),
        ("prefix !tcaxprobe", NSRange(location: 17, length: 0), .matched(NSRange(location: 7, length: 10))),
        ("prefix !tcaxwrong", NSRange(location: 17, length: 0), .rejected),
        ("", NSRange(location: 0, length: 0), .pending),
        ("prefix !tcaxprobe", NSRange(location: 7, length: 10), .rejected)
    ])
    func accessibilityKeywordStateDistinguishesLagFromMismatch(
        _ text: String, _ selected: NSRange, _ expected: TextReplacementPolicy.KeywordState
    ) {
        #expect(
            TextReplacementPolicy.keywordState(value: text, selectedRange: selected, keyword: "!tcaxprobe")
                == expected)
    }

    @Test(
        arguments: [
            ("!tcprobe", NSRange(location: 0, length: 8), "PROBE_OK", true),
            ("!tcprobe", NSRange(location: 0, length: 8), "!tcprobe", false),
            ("keep !tcprobe", NSRange(location: 5, length: 8), "PROBE_OK !tcprobe", false),
            ("!tcprobe", NSRange(location: 0, length: 8), nil, false)
        ] as [(String, NSRange, String?, Bool)])
    func accessibilityReplacementRequiresTheExpectedValueToReadBack(
        _ original: String, _ range: NSRange, _ observed: String?, _ expected: Bool
    ) {
        #expect(
            TextReplacementPolicy.confirmsReplacement(
                originalValue: original, replacementRange: range, insertedText: "PROBE_OK",
                observedValue: observed
            ) == expected)
    }

    @Test func unicodeKeystrokesStayWithinTheFourUnitLimit() {
        let chunks = UnicodeTypingChunk.split(String(repeating: "a", count: 30))
        #expect(UnicodeTypingChunk.maxUTF16Units == 4)
        #expect(chunks.allSatisfy { $0.count <= UnicodeTypingChunk.maxUTF16Units })
    }

    @Test func unicodeChunksReassembleTheInput() {
        let text = "Fix this sentence, 雪が降る 👨‍👩‍👧 — done."
        #expect(UnicodeTypingChunk.split(text).flatMap { $0 } == Array(text.utf16))
    }

    @Test func surrogatePairsStayTogetherAndEmptyTextProducesNoKeystroke() {
        let chunks = UnicodeTypingChunk.split("ab👩🏽‍🚀")
        #expect(
            chunks.allSatisfy { chunk in
                String(decoding: chunk, as: UTF16.self).unicodeScalars.allSatisfy { $0.value != 0xFFFD }
            })
        #expect(UnicodeTypingChunk.split("").isEmpty)
    }

    @Test(arguments: [(15, false, true), (79, true, false)])
    func unconfirmedPasteIsAcceptedOnlyIfAccessibilityCannotReadBack(
        _ attempt: Int, _ readable: Bool, _ accepted: Bool
    ) {
        #expect(
            PasteConfirmationPolicy.acceptsUnconfirmedDelivery(
                attempt: attempt, hadPreviousState: true, readStateAfterPaste: readable
            ) == accepted)
    }

    @Test func temporaryLeaseRestoresAllItemsTypesAndBytes() throws {
        let board = ClipboardFixture()
        try board.seedMultitype()
        let lease = try #require(TemporaryPasteboardLease.begin(text: "Temporary", pasteboard: board))

        #expect(lease.isOwned)
        #expect(board.text == "Temporary")
        let loan = try #require(board.pasteboardItems)
        try #require(loan.count == 1)
        #expect(loan[0].data(forType: ClipboardFixture.firstType) == nil)
        #expect(loan[0].data(forType: ClipboardFixture.secondType) == nil)

        #expect(lease.restoreIfOwned() == .restored(changeCount: board.changeCount))
        let restored = try #require(board.pasteboardItems)
        try #require(restored.count == 2)
        #expect(restored[0].string(forType: .string) == "Original")
        #expect(restored[0].data(forType: ClipboardFixture.firstType) == Data([0, 1, 2, 3]))
        #expect(restored[1].data(forType: ClipboardFixture.secondType) == Data([4, 5, 6]))
        #expect(restored.allSatisfy { !$0.types.contains(ClipboardManager.internalType) })
    }

    @Test func failedTemporaryWriteRestoresTheOriginalAndBaselinesItsMutation() throws {
        let board = ClipboardFixture()
        try board.seedMultitype()
        board.rejectNextWrite = true
        var mutation: Int?

        let lease = TemporaryPasteboardLease.begin(
            text: "Temporary failure", pasteboard: board, onMutation: { mutation = $0 })

        #expect(lease == nil)
        #expect(board.text == "Original")
        #expect(board.pasteboardItems?.count == 2)
        #expect(mutation == board.changeCount)
    }

    @Test func supersededLeaseLeavesTheNewerCopyOnTheBoard() throws {
        let board = ClipboardFixture()
        try board.seedText("Original")
        let lease = try #require(TemporaryPasteboardLease.begin(text: "Temporary again", pasteboard: board))
        try board.seedText("Newer copy")
        #expect(lease.restoreIfOwned() == .superseded)
        #expect(board.text == "Newer copy")
    }

    @Test func temporaryTextRestoresAPreviouslyEmptyBoard() throws {
        let board = ClipboardFixture()
        board.clearContents()
        let lease = try #require(
            TemporaryPasteboardLease.begin(text: "Temporary from empty", pasteboard: board))
        #expect(lease.isOwned)
        #expect(board.text == "Temporary from empty")
        #expect(lease.restoreIfOwned() == .restored(changeCount: board.changeCount))
        #expect(board.pasteboardItems?.isEmpty != false)
    }

    @Test func temporaryTextRestoresAnImageOnlyBoard() throws {
        let board = ClipboardFixture()
        let item = NSPasteboardItem()
        try #require(item.setData(Data([9, 8, 7]), forType: .png))
        try #require(board.writeObjects([item]))
        let lease = try #require(
            TemporaryPasteboardLease.begin(text: "Temporary over image", pasteboard: board))

        #expect(lease.isOwned)
        #expect(board.text == "Temporary over image")
        #expect(lease.restoreIfOwned() == .restored(changeCount: board.changeCount))
        #expect(board.pasteboardItems?.count == 1)
        #expect(board.data(for: .png) == Data([9, 8, 7]))
        #expect(board.text == nil)
    }

    @Test(arguments: [false, true])
    func borrowingASelectionPausesHistoryAndRestoresTheReadersClipboard(_ copyLands: Bool) async throws {
        let board = ClipboardFixture()
        let preferences = try ScratchDefaults("snippet-copy")
        let history = CaptureLog()
        let injector = TextInjector(
            clipboardManager: history,
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name))
        let original = copyLands ? "Original" : "Something the reader copied earlier"
        try board.seedText(original)

        let selection = await injector.borrowSelection(on: board, pollInterval: .zero) {
            #expect(history.pauses == 1)
            if copyLands {
                board.clearContents()
                let item = NSPasteboardItem()
                #expect(item.setString("the selection", forType: .string))
                #expect(board.writeObjects([item]))
            }
            return true
        }

        #expect(selection == (copyLands ? "the selection" : nil))
        #expect(board.text == original)
        #expect(history.baselines == (copyLands ? [board.changeCount] : []))
        #expect(history.pauses == 0)
    }

    @Test func onlyARefusalStopsTheAccessibilityFallback() throws {
        #expect(try AccessibilityText.succeeded(.success))
        #expect(try !AccessibilityText.succeeded(.attributeUnsupported))
        #expect(throws: AccessibilityText.Refusal.denied) {
            try AccessibilityText.succeeded(.apiDisabled)
        }
    }

    @Test(arguments: [false, true])
    func aNewerCopySurvivesASelectionRead(_ cancel: Bool) async throws {
        let board = ClipboardFixture()
        let preferences = try ScratchDefaults("snippet-copy-cancel")
        let history = CaptureLog()
        let injector = TextInjector(
            clipboardManager: history,
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name))
        try board.seedText("Original")
        let reading = Task.immediate {
            await injector.borrowSelection(on: board) { true }
        }
        #expect(history.pauses == 1)
        if cancel {
            reading.cancel()
        } else {
            try board.seedText("the selection")
        }
        try board.seedText("New user copy")
        let count = board.changeCount
        #expect(await reading.value == nil)
        #expect(board.text == "New user copy")
        #expect(board.changeCount == count)
        #expect(history.baselines.isEmpty)
        #expect(history.pauses == 0)
    }

    @Test func overlappingBorrowsCannotReturnTheEarlierClipboardAsASelection() async throws {
        let board = ClipboardFixture()
        let preferences = try ScratchDefaults("snippet-copy-overlap")
        let history = CaptureLog()
        let injector = TextInjector(
            clipboardManager: history,
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name))
        try board.seedText("Secret")

        await confirmation(expectedCount: 1) { copyRequested in
            let first = Task.immediate {
                await injector.borrowSelection(on: board) {
                    copyRequested()
                    return true
                }
            }
            #expect(history.pauses == 1)
            let second = await injector.borrowSelection(on: board) {
                copyRequested()
                return true
            }
            first.cancel()
            #expect(await first.value == nil)
            #expect(second == nil)
        }

        #expect(board.text == "Secret")
    }

    // E7, E8
    @Test(arguments: [false, true])
    func queuedCopyDistinguishesRestoreFromNewCopyOfSameText(_ recopy: Bool) async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-queue")
        let queue = DeliveryQueue()
        let injector = TextInjector(
            clipboardManager: CaptureLog(),
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            deliveryQueue: queue, pasteboard: board)
        let editor = ComposerTextView(frame: .zero)
        Paster.copyPlainText("first", to: board)
        queue.enqueue(isAutomatic: false) {
            guard let lease = injector.beginTemporaryPasteboardLease("first") else {
                Issue.record("Could not start lease")
                return
            }
            injector.deliver(
                InjectedText("second"), target: .ownEditor(editor), expectedKeyword: nil,
                keywordLength: 0, automaticGeneration: nil, copyBeforeInsertion: true)
            #expect(lease.isOwned)
            if recopy { Paster.copyPlainText("first", to: board) }
            injector.finish(lease)
            #expect(board.string(forType: .string) == "first")
        }
        await queue.drain()
        await queue.drain()
        #expect(editor.string == "second")
        #expect(board.string(forType: .string) == (recopy ? "first" : "second"))
    }

    // E10, E11
    @Test(arguments: ["selection", "timeout", "foreign", "cancel"])
    func deliveryWaitsForSelectionAndResumedCapture(_ outcome: String) async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-borrow")
        let history = CaptureLog()
        let editor = ComposerTextView(frame: .zero)
        let injector = TextInjector(
            clipboardManager: history,
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            pasteboard: board
        ) { value, destination in
            #expect(history.pauses == 0)
            #expect(history.preparations == 1)
            return Paster.copyPlainText(value, to: destination)
        }
        let selection = await injector.borrowSelection(on: board, pollInterval: .zero) {
            injector.deliver(
                InjectedText("result"), target: .ownEditor(editor), expectedKeyword: nil,
                keywordLength: 0, automaticGeneration: nil, copyBeforeInsertion: true)
            if outcome == "selection" {
                board.clearContents()
                board.setString("selection", forType: .string)
            } else if outcome == "foreign" {
                Paster.copyPlainText("other", to: board)
                Paster.copyPlainText("newer", to: board)
            } else if outcome == "cancel" {
                injector.prepareForTermination()
            }
            return true
        }
        await injector.drain()
        #expect(selection == (outcome == "selection" ? "selection" : nil))
        #expect(editor.string == (outcome == "cancel" ? "" : "result"))
        let expected = outcome == "foreign" ? "newer" : "result"
        #expect(board.string(forType: .string) == (outcome == "cancel" ? nil : expected))
    }

    // E10
    @Test(arguments: [false, true])
    func selectionWaitsForInsertionsEvenDuringActivation(_ duringActivation: Bool) async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-activation")
        let queue = DeliveryQueue()
        let injector = TextInjector(
            clipboardManager: CaptureLog(),
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            deliveryQueue: queue, pasteboard: board)
        var steps: [String] = []
        func enqueueInsertion() {
            queue.enqueue(isAutomatic: false) { steps.append("insert") }
        }
        if !duringActivation { enqueueInsertion() }
        _ = await injector.copySelection(
            activate: {
                steps.append("activate")
                if duringActivation && steps.count == 1 { enqueueInsertion() }
                return true
            },
            isValid: { true },
            requestCopy: {
                steps.append("copy")
                return false
            })
        await queue.drain()
        let expected = ["insert", "activate", "copy"]
        #expect(steps == (duringActivation ? ["activate"] + expected : expected))
    }

    // E8: restoration must not hide a newer copy made before the loan.
    @Test func queuedCopyRemembersChangesBeforeALaterLease() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-before-lease")
        let queue = DeliveryQueue()
        let injector = TextInjector(
            clipboardManager: CaptureLog(),
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            deliveryQueue: queue, pasteboard: board)
        let editor = ComposerTextView(frame: .zero)
        queue.enqueue(isAutomatic: false) {
            Paster.copyPlainText("newer", to: board)
            guard let lease = injector.beginTemporaryPasteboardLease("loan") else {
                Issue.record("Could not start lease")
                return
            }
            injector.finish(lease)
        }
        injector.deliver(
            InjectedText("result"), target: .ownEditor(editor), expectedKeyword: nil,
            keywordLength: 0, automaticGeneration: nil, copyBeforeInsertion: true)
        await queue.drain()
        #expect(editor.string == "result")
        #expect(board.string(forType: .string) == "newer")
    }

    // E8, E11
    @Test(arguments: [false, true])
    func consecutiveCopiesRespectChangesDuringCapture(_ externalCopy: Bool) async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-consecutive")
        let history = CaptureLog()
        var previous: [String] = []
        history.onPrepare = {
            previous.append(board.string(forType: .string) ?? "")
            if externalCopy && previous.count == 2 { Paster.copyPlainText("newer", to: board) }
        }
        let injector = TextInjector(
            clipboardManager: history,
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            pasteboard: board)
        let editor = ComposerTextView(frame: .zero)
        Paster.copyPlainText("original", to: board)
        for text in ["one", "two"] {
            injector.deliver(
                InjectedText(text), target: .ownEditor(editor), expectedKeyword: nil,
                keywordLength: 0, automaticGeneration: nil, copyBeforeInsertion: true)
        }
        await injector.drain()
        #expect(previous == ["original", "one"])
        #expect(editor.string == "onetwo")
        #expect(board.string(forType: .string) == (externalCopy ? "newer" : "two"))
    }

    // E10: cancelAll clears the queue tail, so capture the drain before termination.
    @Test func terminationStopsDeliveryAlreadyWaitingOnSelection() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-termination")
        let history = CaptureLog()
        let injector = TextInjector(
            clipboardManager: history,
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            pasteboard: board)
        let editor = ComposerTextView(frame: .zero)
        let reading = Task.immediate {
            await injector.borrowSelection(on: board, pollInterval: .seconds(30)) { true }
        }
        defer { reading.cancel() }
        try #require(history.pauses == 1)
        var failed = false
        injector.deliver(
            InjectedText("result"), target: .ownEditor(editor), expectedKeyword: nil,
            keywordLength: 0, automaticGeneration: nil, copyBeforeInsertion: true,
            onFailed: { failed = true })
        let drained = Task.immediate { await injector.drain() }
        await Task { @MainActor in injector.prepareForTermination() }.value
        reading.cancel()
        _ = await reading.value
        await drained.value
        // Only a delivery that actually entered the operation can report failure.
        #expect(failed)
        #expect(board.string(forType: .string) == nil)
        #expect(editor.string.isEmpty)
    }

    // E10
    @Test(arguments: [false, true])
    func selectionRestoresPendingLeaseAndChecksTarget(_ valid: Bool) async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-restore")
        let injector = TextInjector(
            clipboardManager: CaptureLog(),
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            pasteboard: board)
        Paster.copyPlainText("original", to: board)
        let lease = try #require(injector.beginTemporaryPasteboardLease("loan"))
        var requested = false
        _ = await injector.copySelection(
            activate: {
                #expect(!lease.isOwned)
                #expect(board.string(forType: .string) == "original")
                return true
            },
            isValid: { valid },
            requestCopy: {
                requested = true
                return false
            })
        #expect(requested == valid)
    }

    // E5
    @Test func automaticExpansionNeverKeepsACopy() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-automatic")
        let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
        settings.snippetsEnabled = true
        let injector = TextInjector(clipboardManager: CaptureLog(), settings: settings, pasteboard: board)
        let editor = ComposerTextView(frame: .zero)
        let generation = try #require(injector.beginAutomaticExpansion(target: .ownEditor(editor)))
        Paster.copyPlainText("original", to: board)
        let initial = board.changeCount
        injector.deliver(
            InjectedText("result"), target: .ownEditor(editor), expectedKeyword: nil,
            keywordLength: 0, automaticGeneration: generation, copyBeforeInsertion: true)
        await injector.drain()
        #expect(editor.string == "result")
        #expect(board.changeCount == initial)
    }

    // E4 (empty and whitespace), E6, E11
    @Test(arguments: ["text", " ", "\n", "", "failure", "rejected", "ordinary"])
    func manualCopyPrecedesInsertionEvenWhenOneStepFails(_ text: String) async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let preferences = try ScratchDefaults("snippet-delivery")
        let history = CaptureLog()
        let editor = ComposerTextView(frame: .zero)
        editor.isEditable = text != "rejected"
        let injector = TextInjector(
            clipboardManager: history,
            settings: AppSettings(defaults: preferences.defaults, domain: preferences.name),
            pasteboard: board
        ) { value, destination in
            #expect(history.preparations == 1)
            #expect(editor.string.isEmpty)
            return value != "failure" && Paster.copyPlainText(value, to: destination)
        }
        injector.deliver(
            InjectedText(text), target: .ownEditor(editor), expectedKeyword: nil,
            keywordLength: 0, automaticGeneration: nil, copyBeforeInsertion: text != "ordinary")
        await injector.drain()
        let copied = !text.isEmpty && text != "ordinary"
        #expect(history.preparations == (copied ? 1 : 0))
        #expect(board.string(forType: .string) == (copied && text != "failure" ? text : nil))
        #expect(editor.string == (editor.isEditable ? text : ""))
    }

    @MainActor
    private final class CaptureLog: PasteboardCaptureControlling {
        private(set) var pauses = 0
        private(set) var baselines: [Int] = []

        func pauseCapture() { pauses += 1 }
        func resumeCapture() { pauses -= 1 }
        var preparations = 0
        var onPrepare: (() -> Void)?
        func prepareForBellpullPasteboardMutation() {
            preparations += 1
            onPrepare?()
        }
        func synchronizeAfterBellpullPasteboardMutation(changeCount: Int) {
            if pauses == 1 { baselines.append(changeCount) }
        }
    }

    @MainActor
    private final class ClipboardFixture: PasteboardAccess {
        static let firstType = NSPasteboard.PasteboardType("com.example.custom")
        static let secondType = NSPasteboard.PasteboardType("com.example.second")

        private let board = NSPasteboard.withUniqueName()
        var rejectNextWrite = false
        var changeCount: Int { board.changeCount }
        var pasteboardItems: [NSPasteboardItem]? { board.pasteboardItems }
        var text: String? { board.string(forType: .string) }

        isolated deinit { board.releaseGlobally() }

        func data(for type: NSPasteboard.PasteboardType) -> Data? { board.data(forType: type) }
        @discardableResult func clearContents() -> Int { board.clearContents() }

        func writeObjects(_ objects: [any NSPasteboardWriting]) -> Bool {
            if rejectNextWrite {
                rejectNextWrite = false
                return false
            }
            return board.writeObjects(objects)
        }

        func seedText(_ text: String) throws {
            clearContents()
            let item = NSPasteboardItem()
            try #require(item.setString(text, forType: .string))
            try #require(writeObjects([item]))
        }

        func seedMultitype() throws {
            let first = NSPasteboardItem()
            try #require(first.setString("Original", forType: .string))
            try #require(first.setData(Data([0, 1, 2, 3]), forType: Self.firstType))
            let second = NSPasteboardItem()
            try #require(second.setData(Data([4, 5, 6]), forType: Self.secondType))
            try #require(writeObjects([first, second]))
        }
    }
}
