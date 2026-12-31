import Foundation

/// The words around the first place a saved message holds what was searched for, on one line.
enum ChatSearchSnippet {
    /// Characters kept before the match: a sidebar row must still have room for the match itself.
    static let leadLimit = 12
    static let limit = 160

    /// `isCut` says that `lead` itself starts partway through the message.
    static func make(lead: String, rest: String, isCut: Bool) -> String {
        let lead = collapsed(lead)
        var shown = lead.suffix(leadLimit)
        let isShortened = shown.startIndex > lead.startIndex
        if isShortened, lead[lead.index(before: shown.startIndex)] != " ",
            let space = shown.dropLast().firstIndex(of: " ")
        {
            shown = shown[space...]
        }
        let line = String(shown).drop { $0 == " " } + collapsed(rest)
        return String(((isCut || isShortened ? "…" : "") + line).prefix(limit))
            .trimmingCharacters(in: .whitespaces)
    }

    /// Looks only at what a reply shows, so its hidden choices never match.
    static func make(query: String, inReply text: String) -> String? {
        let shown = shown(in: text)
        guard let match = shown.rangeFoldingASCII(of: query) else { return nil }
        return make(
            lead: String(shown[..<match.lowerBound].suffix(leadLimit * 2)),
            rest: String(shown[match.lowerBound...].prefix(limit)),
            isCut: shown.distance(from: shown.startIndex, to: match.lowerBound) > leadLimit * 2)
    }

    /// What `ChatChoices` leaves of a reply. Only fences decide how it reads the options, so with none
    /// before them the text above stays as it is: splitting all of every reply takes seconds.
    private static func shown(in text: String) -> String {
        guard let options = text.rangeFoldingASCII(of: "choices"),
            let lineEnd = text.utf8[..<options.lowerBound].dropLast(optionsLead).lastIndex(of: 0x0A)
        else { return ChatChoices.split(text).text }
        let above = String(text[..<lineEnd])
        guard above.rangeFoldingASCII(of: "```") == nil else { return ChatChoices.split(text).text }
        return above + "\n" + ChatChoices.split(String(text[lineEnd...])).text
    }

    /// Room before the options for the fence and the blank lines that may open them.
    private static let optionsLead = 40

    /// Every run of whitespace becomes one space, kept at the ends so the two halves still join. By
    /// hand: a regex here is most of a search that finds thousands of chats.
    private static func collapsed(_ text: String) -> String {
        var line = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if !scalar.properties.isWhitespace {
                line.append(scalar)
            } else if line.last != " " {
                line.append(" ")
            }
        }
        return String(line)
    }
}
