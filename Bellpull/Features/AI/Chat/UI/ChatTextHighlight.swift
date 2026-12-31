import SwiftUI

/// What find is looking for in one message, handed down so every text it draws marks the words.
struct ChatTextHighlight: Equatable {
    let query: String
    /// The match find is on, when it is in this message; only that one takes the solid mark.
    let current: ChatFindOccurrence?

    /// The id the drawn text holding the current match takes, so the transcript can scroll to it.
    static let currentAnchor = "chat-find-current"

    var anchor: ChatFindAnchor? { current.map { ChatFindAnchor(query: query, match: $0) } }

    func isCurrent(_ leaf: [Int]) -> Bool { current?.leaf == leaf }

    /// The text up to and including the current match, when this leaf holds it.
    func leading(to leaf: [Int], in string: String) -> String? {
        guard isCurrent(leaf), let index = current?.index else { return nil }
        let ranges = ChatFindIndex.ranges(of: query, in: string)
        return ranges.indices.contains(index) ? String(string[..<ranges[index].upperBound]) : nil
    }

    func attributed(_ string: String, leaf: [Int]) -> AttributedString {
        var text = AttributedString(string)
        apply(to: &text, leaf: leaf)
        return text
    }

    /// Marks every match in place, so Markdown's own runs — code, emphasis — stay as they are.
    func apply(to text: inout AttributedString, leaf: [Int]) {
        let plain = String(text.characters)
        // Each match is measured from the last: from the start, one letter in a long text takes seconds.
        var passed = plain.startIndex
        var upper = text.startIndex
        for (index, range) in ChatFindIndex.ranges(of: query, in: plain).enumerated() {
            let start = plain.distance(from: passed, to: range.lowerBound)
            let length = plain.distance(from: range.lowerBound, to: range.upperBound)
            let lower = text.characters.index(upper, offsetBy: start)
            upper = text.characters.index(lower, offsetBy: length)
            passed = range.upperBound
            let solid = current?.leaf == leaf && current?.index == index
            text[lower..<upper].backgroundColor = solid ? Theme.Colors.findCurrent : Theme.Colors.findMatch
            if solid { text[lower..<upper].foregroundColor = Theme.Colors.findCurrentInk }
        }
    }
}

/// One match of one search, so an anchor left from the last one is never taken for the next.
struct ChatFindAnchor: Equatable {
    let query: String
    let match: ChatFindOccurrence
}

/// The match whose anchor is in place: a reply only learns where its text lies a turn after layout.
struct ChatFindAnchorKey: PreferenceKey {
    static var defaultValue: ChatFindAnchor? { nil }
    static func reduce(value: inout ChatFindAnchor?, nextValue: () -> ChatFindAnchor?) {
        value = value ?? nextValue()
    }
}

/// The current match's place in the text it overlays. Scrolling to an id reads its place in the
/// layout, which an offset does not move, so the match hangs under whatever stands above it.
struct ChatFindAnchorMark<Above: View>: View {
    let anchor: ChatFindAnchor
    var height: CGFloat = 1
    @ViewBuilder let above: Above

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            above
            Color.clear.frame(width: 1, height: height).id(ChatTextHighlight.currentAnchor)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .preference(key: ChatFindAnchorKey.self, value: anchor)
    }
}

extension View {
    /// Only the view drawing the current match carries the anchor the transcript scrolls to, on the
    /// match's own line: the text before it, laid out unseen at the same width, ends there.
    func findAnchor(_ highlight: ChatTextHighlight?, leaf: [Int], in string: String) -> some View {
        overlay(alignment: .topLeading) {
            if let anchor = highlight?.anchor, let text = highlight?.leading(to: leaf, in: string) {
                ChatFindAnchorMark(anchor: anchor) {
                    Text(text).fixedSize(horizontal: false, vertical: true).hidden()
                }
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var chatTextHighlight: ChatTextHighlight?
    /// Where the enclosing view sits in its message, built the way `ChatFindIndex.leaves` builds it.
    @Entry var chatFindPath: [Int] = []
    /// A reply's source numbers by URL key; empty everywhere but a finished reply with sources.
    @Entry var chatCitations: [String: Int] = [:]
    @Entry var chatExpandsReasoning = false
}
