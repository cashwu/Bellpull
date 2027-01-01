import Foundation
import Testing

@testable import Bellpull

extension ClipboardSuite {
    /// Clipboard History's side of a chat. The example numbers are those of the chat content design.
    @MainActor
    @Suite("Clipboard Chat Actions")
    final class ClipboardChatActionsTests {
        private let palette = PaletteState()
        private var asked: [UUID] = []
        private var attached: [UUID] = []
        private let item = ClipboardItem(
            id: UUID(), kind: .text, text: "sky", imagePath: nil, createdAt: .distantPast,
            sourceBundleID: nil, pinnedAt: nil)

        private func actions(aiEnabled: Bool = true) -> ClipboardChatActions {
            ClipboardChatActions(
                isEnabled: aiEnabled, palette: palette,
                ask: { [unowned self] in asked.append($0.id) },
                attach: { [unowned self] in attached.append($0.id) })
        }

        @Test func askAIIsOfferedWithAIOn_E1_E14() throws {
            palette.prepare(mode: .clipboard)
            #expect(actions(aiEnabled: false).askItem(for: item) == nil)
            let row = try #require(actions().askItem(for: item))
            #expect(row.title == "Ask AI")
            row.action()
            #expect(asked == [item.id])
            #expect(attached.isEmpty)
        }

        @Test func aFormUnderneathHasNoAskAI_E14() {
            palette.prepare(mode: .quicklinkEditor)
            palette.push(mode: .clipboard)
            #expect(palette.returnsToForm)
            #expect(actions().askItem(for: item) == nil)
        }

        @Test func picksClaimEveryPasteAndCopy_E17() throws {
            palette.prepare(mode: .clipboard)
            #expect(!actions().claims(item))
            #expect(!actions().claims(item, attaches: true))
            #expect(actions().attachItem(for: item) == nil)
            #expect(attached.isEmpty)

            _ = palette.beginChatPick()
            #expect(actions().askItem(for: item) == nil)
            #expect(actions().claims(item))
            #expect(attached.isEmpty)
            #expect(actions().claims(item, attaches: true))
            #expect(attached == [item.id])
            try #require(actions().attachItem(for: item)).action()
            #expect(attached == [item.id, item.id])
            #expect(asked.isEmpty)
        }
    }
}
