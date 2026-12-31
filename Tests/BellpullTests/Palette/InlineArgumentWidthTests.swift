import AppKit
import SwiftUI
import Testing

@testable import Bellpull

extension PaletteSuite {
    @MainActor
    @Suite("Inline Argument Widths")
    struct InlineArgumentWidthTests {
        enum Kind: CaseIterable, Sendable { case inline, raycast }

        /// The host is 300pt wide, and each field's chrome pads it by 6pt a side.
        private let available: CGFloat = 300
        private let padding: CGFloat = 12
        private let gap: CGFloat = 4
        private let compact: CGFloat = 72

        @Test(arguments: Kind.allCases)
        func untouchedEmptyFieldsStayCompact(_ kind: Kind) throws {
            let strip = Strip(kind, ["a", "b"])
            #expect(strip.widths() == [compactWidth(kind), compactWidth(kind)])
        }

        @Test(arguments: Kind.allCases)
        func aSingleFieldFillsTheRowOnceItHoldsAValue(_ kind: Kind) throws {
            let strip = Strip(kind, ["a"], values: ["a": "typed"])
            #expect(strip.widths() == [available - leading(kind) - padding])
        }

        @Test(arguments: Kind.allCases)
        func aSingleEmptyFieldFillsTheRowWhileFocusedAndShrinksAfter(_ kind: Kind) async throws {
            let strip = Strip(kind, ["a"])
            let field = try #require(strip.fields.first)
            try #require(strip.view.window.makeFirstResponder(field))
            #expect(await strip.settles(at: [available - leading(kind) - padding]))
            try #require(strip.view.window.makeFirstResponder(nil))
            #expect(await strip.settles(at: [compactWidth(kind)]))
        }

        @Test(arguments: Kind.allCases)
        func textFieldsShareTheRowEquallyWhicheverIsFocused(_ kind: Kind) async throws {
            let strip = Strip(kind, ["a", "b"])
            let share = (available - leading(kind) - gap) / 2 - padding
            for field in strip.fields {
                try #require(strip.view.window.makeFirstResponder(field))
                #expect(await strip.settles(at: [share, share]))
            }
        }

        @Test func aChoiceFieldStaysCompactBesideAGrowingTextField() throws {
            let strip = Strip(.inline, ["a", "b"], values: ["a": "typed"], choices: ["b"])
            #expect(strip.widths() == [available - gap - (compact + padding) - padding])
        }

        @Test(arguments: Kind.allCases)
        func growingFieldsStayEqualWhenOneNameIsLong(_ kind: Kind) throws {
            let long = String(repeating: "n", count: 18)
            let strip = Strip(kind, ["a", long], values: ["a": "typed"])
            let share = (available - leading(kind) - gap) / 2 - padding
            #expect(strip.widths() == [share, share])
        }

        /// The strip keeps its compact 84pt, and a query that needs less than the rest is never cut.
        @Test(arguments: [(180.0, 180.0), (280.0, 216.0)])
        func theQueryTakesItsWidthBeforeTheFieldsGrow(wanted: CGFloat, given: CGFloat) throws {
            let strip = Strip(.inline, ["a"], values: ["a": "typed"], queryWidth: wanted)
            #expect(strip.widths() == [given, available - given - padding])
        }

        /// Clicking a choice must not move it out from under the pointer.
        @Test func focusingAChoiceKeepsWhateverWidthTheTextFieldsHad() async throws {
            let strip = Strip(.inline, ["a", "b"], choices: ["b"])
            let grown = available - gap - (compact + padding) - padding
            #expect(await strip.focus("b"))
            #expect(await strip.settles(at: [compact]))
            #expect(await strip.focus("a"))
            #expect(await strip.settles(at: [grown]))
            #expect(await strip.focus("b"))
            #expect(await strip.settles(at: [grown]))
            #expect(await strip.focus(nil))
            #expect(await strip.settles(at: [compact]))
        }

        /// A Raycast strip leads with the command's 26pt icon.
        private func leading(_ kind: Kind) -> CGFloat { kind == .raycast ? 26 + gap : 0 }
        private func compactWidth(_ kind: Kind) -> CGFloat { kind == .raycast ? 62 : compact }
    }
}

@MainActor
private struct Strip {
    typealias Kind = PaletteSuite.InlineArgumentWidthTests.Kind

    @Observable final class Focus {
        var requested: String??
        var current: String?
    }

    let view: MountedView
    private let focus = Focus()

    init(
        _ kind: Kind, _ names: [String], values: [String: String] = [:], choices: Set<String> = [],
        queryWidth: CGFloat? = nil
    ) {
        view = MountedView(
            StripFixture(
                kind: kind, names: names, values: values, choices: choices, queryWidth: queryWidth,
                focus: focus
            )
            .environment(PaletteState()), height: 36)
    }

    func focus(_ field: String?) async -> Bool {
        focus.requested = .some(field)
        for _ in 0..<100 {
            view.render()
            if focus.current == field, focus.requested == nil {
                try? await Task.sleep(for: .milliseconds(20))
                return true
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    var fields: [NSTextField] {
        view.views(ofType: NSTextField.self).filter(\.isEditable)
            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }

    func widths() -> [CGFloat] {
        view.render()
        // The frame overhangs the laid-out width by AppKit's alignment insets.
        return fields.map { $0.alignmentRect(forFrame: $0.frame).width.rounded() }
    }

    /// SwiftUI publishes a focus change on a later turn of the main actor.
    func settles(at expected: [CGFloat]) async -> Bool {
        for _ in 0..<100 {
            if widths() == expected { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Widths stayed at \(widths()), expected \(expected)")
        return false
    }
}

private struct StripFixture: View {
    let kind: Strip.Kind
    let names: [String]
    @State var values: [String: String]
    let choices: Set<String>
    let queryWidth: CGFloat?
    let focus: Strip.Focus
    @FocusState private var focused: String?

    var body: some View {
        HStack(spacing: 0) {
            if let queryWidth {
                PaletteSearchField(prompt: "")
                    .headerWidth(queryWidth, floor: 60, besideFields: true)
            }
            switch kind {
            case .inline:
                InlineArgumentFields(
                    arguments: names.map {
                        InlineArgument(id: $0, title: $0, options: choices.contains($0) ? ["x"] : [])
                    },
                    symbol: nil, tint: nil, value: value, focused: $focused,
                    openOptions: { _ in }, onSubmit: {})
            case .raycast:
                RaycastCommandArgumentsRow(
                    arguments: names.compactMap { RaycastExtensionCommandArgument(json: ["name": $0]) },
                    icon: .symbol("globe"), value: value, focused: $focused, onSubmit: {})
            }
            Spacer(minLength: 0).layoutPriority(-1)
        }
        .frame(width: 300)
        .onChange(of: focus.requested) { _, requested in
            guard let requested else { return }
            focused = requested
            focus.requested = nil
        }
        .onChange(of: focused) { focus.current = focused }
        .environment(\.metrics, InterfaceSize.standard.metrics)
    }

    private func value(_ name: String) -> Binding<String> {
        Binding(get: { values[name] ?? "" }, set: { values[name] = $0 })
    }
}
