import Foundation
import Testing

@testable import Bellpull

extension AISuite {
    /// Today's date in a chat's instructions. The example numbers are the design's.
    @Suite("Date Line")
    struct AIDateLineTests {
        private static let api = AIModelSelection.api(
            connection: UUID(uuidString: "8b3d2e74-8c2d-4d90-9e77-2f7da0209c33")!, model: "plain-1",
            effort: nil)
        /// 2026-12-30 16:30 UTC: already Thursday the 31st in Taipei, still Wednesday in New York.
        private static let now = Date(timeIntervalSince1970: 1_798_648_200)
        private static let taipei = TimeZone(identifier: "Asia/Taipei")!
        private static let line = "Today is Thursday, 2026-12-31 (Asia/Taipei)."

        // MARK: The line

        @Test(
            "E1: the day, the weekday and the zone are the Mac's own",
            arguments: [
                ("Asia/Taipei", "Today is Thursday, 2026-12-31 (Asia/Taipei)."),
                ("America/New_York", "Today is Wednesday, 2026-12-30 (America/New_York).")
            ])
        func theLineFollowsTheTimeZone(_ zone: String, _ expected: String) throws {
            let zone = try #require(TimeZone(identifier: zone))
            #expect(AIDateLine.text(for: Self.api, at: Self.now, in: zone) == expected)
        }

        @Test(
            "E2: a route not known to date its own requests gets the line",
            arguments: [
                api, .openCode(model: "m", effort: nil), .grok(model: "m", effort: nil),
                .cursor(model: "m", effort: nil)
            ])
        func theOtherRoutesAreTold(_ model: AIModelSelection) {
            #expect(AIDateLine.text(for: model, at: Self.now, in: Self.taipei) == Self.line)
        }

        @Test(
            "E3: Claude and Codex bring their own date, and the on-device model takes nothing",
            arguments: [
                .claude(model: "sonnet", effort: nil), .codex(model: "gpt-5", effort: nil),
                .appleIntelligence, nil
            ] as [AIModelSelection?])
        func theseRoutesAreNotTold(_ model: AIModelSelection?) {
            #expect(AIDateLine.text(for: model, at: Self.now, in: Self.taipei) == nil)
        }

        // MARK: In the instructions

        @Test("E4: the line follows Bellpull's own text and leaves the last word to the user's")
        func theLineSitsBeforeTheUserPrompt() {
            let composed = AIInstructions.compose(
                userPrompt: "Answer only in haiku.", isEnabled: true, offersChoices: true,
                model: Self.api, dateLine: Self.line)
            #expect(
                composed
                    == [AIPreamble.text, AIPreamble.choices, Self.line, "Answer only in haiku."]
                    .joined(separator: "\n\n"))
        }

        @Test("E5: a preset's chat is told too")
        func theLineSitsBeforeAPreset() {
            let composed = AIInstructions.compose(
                presetInstructions: "Review for SEO.", preambleEnabled: true, offersChoices: false,
                model: Self.api, dateLine: Self.line)
            #expect(
                composed == [AIPreamble.text, Self.line, "Review for SEO."].joined(separator: "\n\n"))
        }

        @Test("E6: with the system prompt off nothing is added, and a preset still rides alone")
        func theSystemPromptSwitchWithholdsTheLine() {
            let chat = AIInstructions.compose(
                userPrompt: "Answer only in haiku.", isEnabled: false, offersChoices: true,
                model: Self.api, dateLine: Self.line)
            #expect(chat == nil)
            let preset = AIInstructions.compose(
                presetInstructions: "Review for SEO.", preambleEnabled: false, offersChoices: true,
                model: Self.api, dateLine: Self.line)
            #expect(preset == "Review for SEO.")
        }
    }
}
