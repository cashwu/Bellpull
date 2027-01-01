import AppKit
import Testing

@testable import Bellpull

extension AISuite {
    /// Part of the screen attached to a chat. The example numbers are the design's.
    @MainActor
    @Suite("Ask AI About Screenshot", .timeLimit(.minutes(1)))
    struct ScreenshotChatTests {
        private typealias Chat = AISuite.AIChatTests
        private typealias Outcome = ScreenCaptureTool.Outcome

        private static func picture(width: Int = 2, height: Int = 2) throws -> Data {
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                    bytesPerRow: 0, bitsPerPixel: 0))
            return try #require(bitmap.representation(using: .png, properties: [:]))
        }

        private static func started(_ chat: AIChatState) async {
            chat.send("Hello", using: Chat.ScriptedProvider(rounds: [[.text("Hi"), .finished]]))
            await Chat.settled(chat)
        }

        // MARK: The command

        @Test("E1: the picture waits in an empty chat and nothing is sent")
        func itIsAttachedAndNotSent() async throws {
            let desk = try Desk(.picture(Self.picture()))
            await desk.coordinator.ask()?.value
            #expect(desk.quickAI.pendingAttachments.compactMap(\.image).count == 1)
            #expect(desk.quickAI.pendingAttachments.first?.preview != nil)
            #expect(desk.events == [.close, .capture, .show("")])
            #expect(desk.quickAI.session.messages.isEmpty)
        }

        @Test("R4: a large picture is made smaller, like a pasted one")
        func aLargePictureIsBounded() async throws {
            let desk = try Desk(.picture(Self.picture(width: 3_136, height: 200)))
            await desk.coordinator.ask()?.value
            let image = try #require(desk.quickAI.pendingAttachments.first?.image)
            #expect(NSBitmapImageRep(data: image.data)?.pixelsWide == 1_568)
        }

        @Test("E2: a cancelled selection opens nothing, says nothing and leaves the chat as it was")
        func cancellingLeavesEverything() async throws {
            let desk = try Desk(.cancelled)
            desk.quickAI.usePreset(ChatPreset(name: "Comic", instructions: "Draw."))
            await desk.coordinator.ask()?.value
            #expect(desk.events == [.close, .capture])
            #expect(desk.quickAI.pendingAttachments.isEmpty)
            #expect(desk.quickAI.session.preset != nil)
        }

        @Test("E5: a chat with messages is left in history, and the new one has only the picture")
        func aStartedChatIsLeft() async throws {
            let desk = try Desk(.picture(Self.picture()))
            await Self.started(desk.quickAI)
            let earlier = desk.quickAI.session.id
            desk.quickAI.attach(Chat.image(1))
            desk.line = "abc"
            await desk.coordinator.ask()?.value
            #expect(desk.quickAI.pendingAttachments.count == 1)
            #expect(desk.quickAI.session.messages.isEmpty)
            #expect(desk.events.last == .show(""))
            #expect(desk.history.conversations.map(\.id) == [earlier])
        }

        @Test("E5: an empty chat keeps its files and the typed line, and drops its preset")
        func anEmptyChatIsUsed() async throws {
            let desk = try Desk(.picture(Self.picture()))
            desk.quickAI.usePreset(ChatPreset(name: "Comic", instructions: "Draw."))
            desk.quickAI.attach(Chat.image(1))
            desk.line = "abc"
            // The closed palette forgets its line when it goes back to the launcher at once.
            desk.onCapture = { desk.line = nil }
            await desk.coordinator.ask()?.value
            #expect(desk.quickAI.pendingAttachments.count == 2)
            #expect(desk.events.last == .show("abc"))
            #expect(desk.quickAI.session.preset == nil)
        }

        @Test("E11: a full chat opens and says so")
        func aFullChatOpens() async throws {
            let desk = try Desk(.picture(Self.picture()))
            for index in 0..<AIAttachmentBudget.maxCount { desk.quickAI.attach(Chat.image(UInt8(index))) }
            await desk.coordinator.ask()?.value
            #expect(desk.quickAI.pendingAttachments.count == AIAttachmentBudget.maxCount)
            #expect(desk.events == [.close, .capture, .show(""), .refuse(.count)])
        }

        @Test("E6: a model that cannot see stops the command before the selection")
        func aBlindModelStopsTheCommand() async throws {
            let desk = try Desk(.picture(Self.picture()))
            desk.defaultReadsImages = false
            await desk.coordinator.ask()?.value
            #expect(desk.events == [.close, .refuse(.imagesUnsupported)])
            #expect(desk.quickAI.pendingAttachments.isEmpty)
        }

        @Test("E7: a blind model the command leaves behind does not stop it", arguments: [true, false])
        func aBlindModelLeftBehindIsNoMatter(_ hasMessages: Bool) async throws {
            let desk = try Desk(.picture(Self.picture()))
            if hasMessages {
                desk.quickAI.setModel(.appleIntelligence)
                await Self.started(desk.quickAI)
            } else {
                desk.quickAI.usePreset(
                    ChatPreset(name: "Comic", instructions: "Draw.", model: .appleIntelligence))
            }
            await desk.coordinator.ask()?.value
            #expect(desk.events == [.close, .capture, .show("")])
            #expect(desk.quickAI.pendingAttachments.count == 1)
            #expect(desk.quickAI.session.model == nil)
        }

        @Test("E6: a blind model picked in the empty chat the command uses stops it")
        func theEmptyChatsModelStopsTheCommand() async throws {
            let desk = try Desk(.picture(Self.picture()))
            desk.quickAI.setModel(.appleIntelligence)
            await desk.coordinator.ask()?.value
            #expect(desk.events == [.close, .refuse(.imagesUnsupported)])
        }

        @Test("R1: the command belongs to AI, and asks when a link opens it")
        func theCommandBelongsToAI() {
            #expect(CommandID(rawValue: "command:ask-about-screenshot") == .askAboutScreenshot)
            #expect(SettingsTab.ai.ownedCommands.contains(.askAboutScreenshot))
            #expect(DeepLinkConsentPolicy.requiresConsent(.command(.askAboutScreenshot)))
        }

        // MARK: The attach menus

        @Test("E3: Quick AI is kept while hidden and comes back, with or without a picture", arguments: [true, false])
        func quickAIComesBack(_ picks: Bool) async throws {
            let desk = try Desk(picks ? .picture(Self.picture()) : .cancelled)
            await Self.started(desk.quickAI)
            let chat = desk.quickAI
            var held: [Bool] = []
            desk.onEvent = { held.append(desk.coordinator.holdsQuickAI) }
            await desk.coordinator.attach(to: chat)?.value
            #expect(desk.events == [.close, .capture, .reopen])
            #expect(held == [true, true, true])
            #expect(!desk.coordinator.holdsQuickAI)
            #expect(chat.pendingAttachments.count == (picks ? 1 : 0))
            #expect(chat.session.messages.count == 2, "the same chat goes on")
            #expect(chat.stagingReads == 0)
        }

        @Test("E4: the window's picture goes to its chat and Quick AI stays out of it")
        func theWindowTakesThePicture() async throws {
            let desk = try Desk(.picture(Self.picture()))
            var held: [Bool] = []
            desk.onEvent = { held.append(desk.coordinator.holdsQuickAI) }
            await desk.coordinator.attach(to: desk.chats.window)?.value
            #expect(desk.chats.window.pendingAttachments.count == 1)
            #expect(desk.quickAI.pendingAttachments.isEmpty)
            #expect(desk.events == [.close, .capture])
            #expect(held == [false, false])
        }

        @Test("E6: from the menu, a model that cannot see leaves Quick AI open")
        func aBlindModelLeavesQuickAIOpen() async throws {
            let desk = try Desk(.picture(Self.picture()))
            desk.defaultReadsImages = false
            await desk.coordinator.attach(to: desk.quickAI)?.value
            #expect(desk.events == [.refuse(.imagesUnsupported)])
        }

        @Test("E10: a picture for a chat sent, cleared or replaced meanwhile is dropped and explained", arguments: Change.allCases)
        private func aLatePictureIsDropped(_ change: Change) async throws {
            let desk = try Desk(.picture(Self.picture()))
            let chat = desk.chats.window
            await Self.started(chat)
            desk.onCapture = {
                switch change {
                case .sent: chat.send("Next", using: Chat.ScriptedProvider(rounds: [[.finished]]))
                case .cleared: chat.clearAttachments()
                case .replaced: desk.chats.newWindowChat()
                }
            }
            await desk.coordinator.attach(to: chat)?.value
            #expect(chat.pendingAttachments.isEmpty)
            #expect(desk.chats.window.pendingAttachments.isEmpty)
            #expect(desk.events.last == .refuse(.screenshotStale))
        }

        // MARK: Permission

        @Test("E8: macOS asks the first time, and after that the dialog explains", arguments: [true, false])
        func permissionIsAskedOnce(_ fromMenu: Bool) async throws {
            let desk = try Desk(.picture(Self.picture()), isGranted: false)
            func run() async {
                let task =
                    fromMenu
                    ? desk.coordinator.attach(to: desk.quickAI) : desk.coordinator.ask()
                await task?.value
            }
            await run()
            #expect(desk.events.filter { $0 != .close } == [.request])
            await run()
            #expect(desk.events.filter { $0 != .close } == [.request, .explain])
            #expect(desk.quickAI.pendingAttachments.isEmpty)
        }

        @Test("E13: the permission is not asked, denied, then granted")
        func thePermissionHasThreeStates() async throws {
            let scratch = try ScratchDefaults()
            var requests = 0
            func make(_ isGranted: Bool) -> ScreenCaptureAccess {
                ScreenCaptureAccess(
                    defaults: scratch.defaults, isGranted: { isGranted }, request: { requests += 1 })
            }
            let access = make(false)
            let granted = make(true)
            #expect(access.status == .notAsked)
            access.ask()
            #expect(requests == 1)
            #expect(access.status == .denied)
            #expect(await access.statusOffMain() == .denied)
            #expect(granted.status == .granted)
            #expect(await granted.statusOffMain() == .granted)
        }

        // MARK: While the selection is up

        @Test("E9: a second press adds nothing while the selection is up, and one after it does")
        func aSecondPressIsIgnored() async throws {
            let desk = try Desk(.picture(Self.picture()))
            let first = desk.coordinator.ask()
            #expect(first != nil)
            #expect(desk.coordinator.ask() == nil)
            #expect(desk.coordinator.attach(to: desk.quickAI) == nil)
            await first?.value
            #expect(desk.quickAI.pendingAttachments.count == 1)
            await desk.coordinator.ask()?.value
            #expect(desk.quickAI.pendingAttachments.count == 2)
        }

        @Test("E9: turning AI off meanwhile attaches nothing and opens nothing", arguments: [true, false])
        func turningAIOffDropsIt(_ fromMenu: Bool) async throws {
            let desk = try Desk(.picture(Self.picture()))
            desk.onCapture = { desk.isEnabled = false }
            let task =
                fromMenu
                ? desk.coordinator.attach(to: desk.chats.window) : desk.coordinator.ask()
            await task?.value
            #expect(desk.events == [.close, .capture])
            #expect(desk.quickAI.pendingAttachments.isEmpty)
            #expect(desk.chats.window.pendingAttachments.isEmpty)
            #expect(desk.coordinator.ask() == nil)
        }

        @Test("E12: a picture that could not be taken is explained", arguments: [Outcome.failed, .picture(Data("no".utf8))])
        private func aFailureIsExplained(_ outcome: Outcome) async throws {
            let desk = try Desk(outcome)
            await desk.coordinator.ask()?.value
            #expect(desk.events == [.close, .capture, .refuse(.screenshotFailed)])
            await desk.coordinator.attach(to: desk.quickAI)?.value
            #expect(desk.events.suffix(4) == [.close, .capture, .reopen, .refuse(.screenshotFailed)])
            #expect(desk.quickAI.pendingAttachments.isEmpty)
        }

        // MARK: The tool

        /// Stands in for `screencapture`, which takes the file to write as its last argument.
        private func run(_ script: String) async throws -> (outcome: Outcome, left: [String]) {
            let files = FileManager.default
            let folder = files.temporaryDirectory.appending(path: UUID().uuidString)
            let output = folder.appending(path: "output")
            try files.createDirectory(at: output, withIntermediateDirectories: true)
            defer { try? files.removeItem(at: folder) }
            let tool = folder.appending(path: "tool")
            try Data("#!/bin/sh\nfor file; do :; done\n\(script)\n".utf8).write(to: tool)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
            let outcome = await ScreenCaptureTool.run(tool, in: output)
            return (outcome, try files.contentsOfDirectory(atPath: output.path))
        }

        @Test("R3, R4: no shadow and no sound, and the picture is read and its file removed")
        func thePictureIsRead() async throws {
            let result = try await run(#"printf '%s ' "$@" > "$file""#)
            guard case .picture(let data) = result.outcome else {
                Issue.record("no picture")
                return
            }
            #expect(String(decoding: data, as: UTF8.self).hasPrefix("-i -o -x /"))
            #expect(result.left.isEmpty)
        }

        @Test("E2, E12: no picture is a cancel, unless the tool says what went wrong")
        func aCancelIsNotAFailure() async throws {
            #expect(try await run("exit 0").outcome == .cancelled)
            #expect(try await run("exit 1").outcome == .cancelled)
            #expect(try await run("echo 'could not create image from rect' >&2; exit 1").outcome == .failed)
            let missing = URL(filePath: "/nonexistent/tool")
            #expect(await ScreenCaptureTool.run(missing) == .failed)
        }

        // MARK: Support

        private enum Change: CaseIterable { case sent, cleared, replaced }

        private enum Event: Equatable {
            case close, capture, reopen, request, explain
            case show(String)
            case refuse(ChatAttachmentRefusal)
        }

        @MainActor
        private final class Desk {
            private let scratch: Chat.ChatScratch
            private let preferences: ScratchDefaults
            let chats: AIChatSurfacesState
            var isEnabled = true
            /// Apple Intelligence never does.
            var defaultReadsImages = true
            /// Quick AI's line, nil once the palette has left its screen.
            var line: String?
            var onCapture: () -> Void = {}
            var onEvent: () -> Void = {}
            private(set) var events: [Event] = [] { didSet { onEvent() } }
            private(set) var coordinator: ScreenshotChatCoordinator!

            var quickAI: AIChatState { chats.quickAI }
            var history: ChatHistoryStore { scratch.store }

            init(_ outcome: Outcome, isGranted: Bool = true) throws {
                scratch = try Chat.ChatScratch()
                preferences = try ScratchDefaults()
                chats = AIChatSurfacesState(history: scratch.store)
                coordinator = ScreenshotChatCoordinator(
                    chats: chats,
                    access: ScreenCaptureAccess(
                        defaults: preferences.defaults, isGranted: { isGranted },
                        request: { [unowned self] in events.append(.request) }),
                    tool: ScreenCaptureTool { [unowned self] in
                        await captured()
                        return outcome
                    },
                    host: ScreenshotChatCoordinator.Host(
                        isEnabled: { [unowned self] in isEnabled },
                        mayReadImages: { [unowned self] in $0 != .appleIntelligence && defaultReadsImages },
                        typedLine: { [unowned self] in line },
                        closePalette: { [unowned self] in events.append(.close) },
                        show: { [unowned self] in events.append(.show($0)) },
                        reopen: { [unowned self] _ in events.append(.reopen) },
                        refuse: { [unowned self] in events.append(.refuse($0)) },
                        explainAccess: { [unowned self] in events.append(.explain) }))
            }

            private func captured() {
                events.append(.capture)
                onCapture()
            }
        }
    }
}
