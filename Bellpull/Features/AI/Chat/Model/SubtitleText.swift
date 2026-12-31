import Foundation

/// What a subtitle file says, without the numbers and times that make up half of it.
enum SubtitleText {
    /// A file with no times in it is no subtitle, whatever its name, so it comes back untouched.
    static func text(from contents: String, fileName: String) -> String {
        let isWebVTT = (fileName as NSString).pathExtension.lowercased() == "vtt"
        let written = contents.trimmingPrefix("\u{FEFF}")
            .split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }
        let lines = written.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let times = Set(lines.indices.filter { isTime(lines[$0]) })
        guard !times.isEmpty else { return contents }

        var spoken: [String] = []
        var isSpeech = !isWebVTT
        for (index, line) in lines.enumerated() {
            if times.contains(index) {
                isSpeech = true
                continue
            }
            if times.contains(index + 1), isNumber(line) { continue }
            if isWebVTT {
                // Everything outside a timed block is a header, a note, a style or a subtitle's name.
                // Only a line with nothing on it ends a block; one holding a space is part of it.
                if index == 0 || written[index - 1].isEmpty { isSpeech = false }
                guard isSpeech else { continue }
            }
            let words = isWebVTT ? withoutWordTimes(line) : line
            if !words.isEmpty { spoken.append(words) }
        }
        return spoken.joined(separator: "\n")
    }

    private static func isTime(_ line: String) -> Bool {
        // Most lines hold no arrow, and a match costs far more than looking for one.
        line.utf8.contains(0x3E)
            && line.prefixMatch(
                of: /(?:\d+:)?\d{1,2}:\d{2}(?:[,.]\d{1,3})?\s*-->\s*(?:\d+:)?\d{1,2}:\d{2}(?:[,.]\d{1,3})?/) != nil
    }

    private static func isNumber(_ line: String) -> Bool {
        !line.isEmpty && line.utf8.allSatisfy { (0x30...0x39).contains($0) }
    }

    /// Captions timed word by word carry a time and a class tag around each one.
    private static func withoutWordTimes(_ line: String) -> String {
        guard line.utf8.contains(0x3C) else { return line }
        return line.replacing(/<(?:\d+:)?\d{2}:\d{2}\.\d{3}>|<c(?:[.\s][^<>]*)?>|<\/c>/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
