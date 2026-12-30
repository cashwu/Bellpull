import AppKit
import Testing
import UniformTypeIdentifiers

@testable import Tinycast

extension AISuite {
    /// Subtitle files sent from Finder. The example numbers are the design's.
    @MainActor
    @Suite("Subtitles from Finder", .timeLimit(.minutes(1)))
    struct SubtitleServiceTests {
        private typealias Mac = ChatPresetCoordinatorTests.Mac

        private static let files = [URL(filePath: "/tmp/talk.srt"), URL(filePath: "/tmp/talk.vtt")]

        // MARK: The chat

        @Test("E7: the chosen preset starts a chat with the files, and nothing is sent")
        func theChosenPresetTakesTheFiles() throws {
            let mac = try Mac()
            let summary = try mac.save("Video Summary")
            mac.settings.subtitlePresetID = summary.id
            mac.coordinator.startSubtitleChat(files: Self.files)
            #expect(mac.shown == [.window])
            #expect(mac.attached.map(\.files) == [Self.files])
            let chat = try #require(mac.attached.first?.chat)
            #expect(chat === mac.chats.window)
            #expect(chat.session.preset?.presetID == summary.id)
            #expect(chat.session.messages.isEmpty)
        }

        @Test("E7: a preset that opens in Quick AI takes them there")
        func quickAIPresetsTakeThemThere() throws {
            let mac = try Mac()
            let summary = try mac.save("Video Summary", opensIn: .quickAI)
            mac.settings.subtitlePresetID = summary.id
            mac.coordinator.startSubtitleChat(files: Self.files)
            #expect(mac.shown == [.quickAI])
            #expect(mac.attached.first?.chat === mac.chats.quickAI)
        }

        @Test("E8: with no preset chosen, or the chosen one gone, a plain chat takes them")
        func aPlainChatTakesThem() throws {
            let mac = try Mac()
            let other = try mac.save("Other")
            for missing in [nil, UUID()] {
                mac.settings.subtitlePresetID = missing
                mac.chats.window.usePreset(other)
                mac.coordinator.startSubtitleChat(files: Self.files)
                #expect(mac.attached.last?.chat === mac.chats.window)
                #expect(mac.chats.window.session.preset == nil)
            }
            #expect(mac.attached.count == 2)
            #expect(mac.shown == [.window, .window])
        }

        @Test("E9: a chat with messages is left as it was, and an empty one keeps its files", arguments: [true, false])
        func aUsedChatIsLeftAlone(_ choosesPreset: Bool) throws {
            let mac = try Mac()
            if choosesPreset { mac.settings.subtitlePresetID = try mac.save("Video Summary").id }
            let used = mac.chats.window
            used.startNewChat(question: "Hi", answer: "Hello")
            mac.coordinator.startSubtitleChat(files: Self.files)
            let fresh = mac.chats.window
            #expect(fresh !== used)
            #expect(used.session.messages.count == 2)
            fresh.attach(
                ChatAttachment(
                    payload: .document(AIDocument(data: Data("a".utf8), mimeType: "text/plain", name: "a.txt")),
                    name: "a.txt", preview: nil))
            mac.coordinator.startSubtitleChat(files: Self.files)
            #expect(mac.chats.window === fresh)
            #expect(fresh.pendingAttachments.map(\.name) == ["a.txt"])
            #expect(mac.attached.map(\.files) == [Self.files, Self.files])
            #expect(mac.attached.allSatisfy { $0.chat === fresh })
        }

        @Test("E10: with AI off it only says so")
        func aiOffSaysSo() throws {
            let mac = try Mac()
            mac.isEnabled = false
            mac.coordinator.startSubtitleChat(files: Self.files)
            #expect(mac.reports.count == 1)
            #expect(mac.shown.isEmpty)
            #expect(mac.attached.isEmpty)
        }

        @Test("E10: a preset left with only the on-device model asks for another and takes nothing")
        func theOnDeviceModelTakesNothing() throws {
            let mac = try Mac(appleIntelligence: true)
            let summary = try mac.save("Video Summary")
            mac.settings.subtitlePresetID = summary.id
            mac.coordinator.startSubtitleChat(files: Self.files)
            #expect(mac.needingModel == [summary])
            #expect(mac.shown.isEmpty)
            #expect(mac.attached.isEmpty)
        }

        // MARK: The setting

        @Test("E12: the choice reaches the other process, and is forgotten when cleared")
        func theChoiceIsShared() throws {
            let preferences = try ScratchDefaults("subtitle-preset")
            let (main, settings) = (
                AISettingsStore(defaults: preferences.defaults), AISettingsStore(defaults: preferences.defaults)
            )
            #expect(main.subtitlePresetID == nil)
            let id = UUID()
            settings.subtitlePresetID = id
            main.reload()
            #expect(main.subtitlePresetID == id)
            settings.subtitlePresetID = nil
            main.reload()
            #expect(main.subtitlePresetID == nil)
        }

        @Test("E12: settings.json and folder sync carry it, a backup does not")
        func whereTheChoiceTravels() {
            #expect(SyncSettingScope.category(of: .aiSubtitlePreset) == .otherSettings)
            #expect(SettingsBackupCoverage.deliberatelyExcluded[AppSettingsKey.aiSubtitlePreset.rawValue] != nil)
            let id = UUID()
            #expect(UUID?(settingsJSON: id.settingsJSON) == .some(id))
            #expect(UUID?(settingsJSON: .null) == .some(nil))
            #expect(UUID?(settingsJSON: "not an ID") == nil)
        }

        // MARK: The service

        private func send(_ urls: [URL], to service: SubtitleService) {
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            pasteboard.writeObjects(urls as [NSURL])
            service.sendSubtitles(pasteboard, userData: nil, error: nil)
        }

        @Test("E11: files sent before the app has started wait for it, once")
        func earlyFilesWait() {
            let service = SubtitleService()
            var received: [[URL]] = []
            send(Self.files, to: service)
            service.start { received.append($0) }
            #expect(received == [Self.files])
            send([Self.files[0]], to: service)
            #expect(received == [Self.files, [Self.files[0]]])
        }

        @Test("Only files count, so a web address does nothing")
        func webAddressesAreIgnored() throws {
            let service = SubtitleService()
            var received = 0
            service.start { _ in received += 1 }
            send([try #require(URL(string: "https://example.com/talk.srt"))], to: service)
            #expect(received == 0)
        }

        /// Finder finds the service only through these, and nothing else fails when they drift.
        @Test("E13: Info.plist offers both formats, and no other text file, to a method that exists")
        func theServiceIsDeclared() throws {
            let services = try #require(Bundle.main.object(forInfoDictionaryKey: "NSServices") as? [[String: Any]])
            let service = try #require(services.first)
            #expect(services.count == 1)
            let message = try #require(service["NSMessage"] as? String)
            #expect(SubtitleService().responds(to: Selector("\(message):userData:error:")))
            let name = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String)
            #expect(service["NSPortName"] as? String == name)
            let accepted = try #require(service["NSSendFileTypes"] as? [String])
            for ext in ["srt", "vtt"] {
                let type = try #require(UTType(filenameExtension: ext))
                #expect(accepted.contains(type.identifier))
            }
            #expect(!accepted.contains(UTType.plainText.identifier))
        }
    }
}
