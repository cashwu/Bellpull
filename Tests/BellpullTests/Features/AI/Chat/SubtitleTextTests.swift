import Foundation
import Testing

@testable import Bellpull

extension AISuite {
    /// Subtitle files in a chat. The example numbers are the design's.
    @Suite("Subtitle Text")
    struct SubtitleTextTests {
        private func srt(_ contents: String) -> String {
            SubtitleText.text(from: contents, fileName: "talk.srt")
        }

        private func vtt(_ contents: String) -> String {
            SubtitleText.text(from: contents, fileName: "talk.VTT")
        }

        @Test("E1: only what was said is left")
        func numbersAndTimesGo() {
            let contents = """
                1
                00:00:01,000 --> 00:00:02,500
                大家好

                2
                00:00:02,500 --> 00:00:04,000
                - Welcome back.
                - Thanks.

                """
            #expect(srt(contents) == "大家好\n- Welcome back.\n- Thanks.")
        }

        @Test("E2: a spoken number stays while the next subtitle's own number goes")
        func aSpokenNumberStays() {
            let contents = """
                3
                00:00:01,000 --> 00:00:02,000
                42

                4
                00:00:02,000 --> 00:00:03,000
                Exactly.
                """
            #expect(srt(contents) == "42\nExactly.")
        }

        @Test("E3: line endings, a byte-order mark, positions and missing blank lines")
        func untidyFilesReadTheSame() {
            let contents =
                "\u{FEFF}1\r\n00:00:01,000 --> 00:00:02,000 X1:40 X2:600\r\nOne\r\n"
                + "2\r\n0:00:02.000 --> 0:00:03.000\r\nTwo\r\n"
            #expect(srt(contents) == "One\nTwo")
        }

        @Test("E3: an arrow in a spoken line is not a time")
        func anArrowInALineStays() {
            #expect(srt("1\n00:00:01,000 --> 00:00:02,000\nGo from A --> B") == "Go from A --> B")
        }

        @Test("E4: a WebVTT file's header, notes, styles, names and word times go")
        func webVTTKeepsOnlySpeech() {
            let contents = """
                WEBVTT Kind: captions
                Language: en

                STYLE
                ::cue { color: lime }

                REGION
                id:fred

                NOTE written by hand
                over two lines

                intro
                00:01.000 --> 00:02.000 align:start position:0%
                <v Ann>Hello<00:00:01.500><c> there</c>

                NOTE between two subtitles
                over two lines

                outro
                00:00:02.000 --> 00:00:03.000
                NOTE that this is said
                <i>42</i>
                """
            #expect(vtt(contents) == "<v Ann>Hello there\nNOTE that this is said\n<i>42</i>")
        }

        @Test("E4: a line holding only a space does not end a WebVTT subtitle", arguments: [" ", "\u{A0}", "\t", "\u{2028}"])
        func aBlankLookingLineKeepsWhatFollows(_ blank: String) {
            let contents = "WEBVTT\n\n00:01.000 --> 00:02.000\n\(blank)\nhey\n\(blank)\neveryone\n"
            #expect(vtt(contents) == "hey\neveryone")
        }

        @Test("E4: a number above a time goes from WebVTT even with no blank line before it")
        func webVTTNumbersGoWithoutBlankLines() {
            let contents = "WEBVTT\n\n1\n00:01.000 --> 00:02.000\n42\nOne\n2\n00:02.000 --> 00:03.000\nTwo"
            #expect(vtt(contents) == "42\nOne\nTwo")
        }

        @Test("E4: a line separator within a WebVTT line does not end the subtitle")
        func aLineSeparatorKeepsWhatFollows() {
            #expect(vtt("WEBVTT\n\n00:01.000 --> 00:02.000\nhey\u{2028}\r\neveryone") == "hey\neveryone")
            #expect(vtt("WEBVTT\n\n00:01.000 --> 00:02.000\n<c>\u{2028}</c>").isEmpty)
        }

        @Test("E4: an unclosed word tag takes nothing past the next tag")
        func anUnclosedTagStopsAtTheNext() {
            #expect(vtt("WEBVTT\n\n00:01.000 --> 00:02.000\n<c <c>x") == "<c x")
        }

        @Test("E6: a file with no times is left alone, and one with nothing but times is empty")
        func filesThatAreNotSubtitles() {
            let plain = "1\n\nJust some notes.\n"
            #expect(srt(plain) == plain)
            #expect(vtt("WEBVTT\n\nNo times here") == "WEBVTT\n\nNo times here")
            #expect(srt("1\n00:00:01,000 --> 00:00:02,000\n\n2\n00:00:02,000 --> 00:00:03,000\n").isEmpty)
        }
    }

    /// Files read from disk as the composer stages them.
    @MainActor
    @Suite("Subtitle Attachments")
    struct SubtitleAttachmentTests {
        private let folder: ScratchDirectory

        init() throws { folder = try ScratchDirectory("subtitles") }

        private func read(_ name: String, _ contents: String) throws -> ChatAttachmentReader.Outcome {
            let file = folder.url.appending(path: name)
            try Data(contents.utf8).write(to: file)
            return ChatAttachmentReader.read(file)
        }

        /// One subtitle, padded with speech to an exact size.
        private func subtitle(bytes: Int) -> String {
            let head = "1\n00:00:01,000 --> 00:00:02,000\n"
            return head + String(repeating: "a", count: bytes - head.utf8.count)
        }

        private func refusal(_ outcome: ChatAttachmentReader.Outcome) -> ChatAttachmentRefusal? {
            guard case .failed(let refusal) = outcome else { return nil }
            return refusal
        }

        @Test("E1: a sent subtitle file carries its name and its speech, and no times")
        func aSentSubtitleCarriesOnlySpeech() throws {
            let outcome = try read(
                "talk.SRT", "1\n00:00:01,000 --> 00:00:02,000\nHello\n\n2\n00:00:02,000 --> 00:00:03,000\nBye\n")
            guard case .staged(let staged) = outcome, case .document(let document) = staged.payload else {
                Issue.record("not staged: \(outcome)")
                return
            }
            var session = ChatSession()
            session.append(ChatMessage(role: .user, text: "Summarize", documents: [document]))
            let sent = try #require(session.requestMessages().last?.text)
            #expect(sent == "Attached file: talk.SRT\n```srt\nHello\nBye\n```\n\nSummarize")
        }

        @Test("E5: a subtitle may be 256 KB as saved, any other text file 32 KB")
        func onlySubtitlesGetTheHigherLimit() throws {
            let limit = 256 * 1_024
            #expect(refusal(try read("full.srt", subtitle(bytes: limit))) == nil)
            #expect(refusal(try read("full.vtt", subtitle(bytes: limit))) == nil)
            let over = refusal(try read("over.srt", subtitle(bytes: limit + 1)))
            #expect(over?.message.contains("256") == true)
            let text = refusal(try read("long.txt", String(repeating: "a", count: 32 * 1_024 + 1)))
            #expect(text?.message.contains("32") == true)
        }

        @Test("E6: a subtitle file with no speech is refused, and plain text in one is attached")
        func aSubtitleWithNoSpeechIsRefused() throws {
            let empty = refusal(try read("empty.srt", "1\n00:00:01,000 --> 00:00:02,000\n\n"))
            #expect(empty == .emptySubtitle)
            #expect(refusal(try read("nothing.srt", "")) == .emptySubtitle)
            #expect(refusal(try read("notes.srt", "Just some notes.")) == nil)
        }
    }
}
