import Foundation

/// One titled run of images; `start` is the flat selection index of its first one.
struct ScreenshotSection: Equatable, Identifiable {
    /// Its position: a date in the future can make a title come up twice.
    let id: Int
    let title: String
    let images: ArraySlice<ScreenshotImage>

    var start: Int { images.startIndex }
}

/// The sections on screen, kept so that moving the selection never groups thousands of images again.
@MainActor
final class ScreenshotSections {
    private let bucket: (Date) -> DateBucket
    private var kept: (query: String, images: [ScreenshotImage], sections: [ScreenshotSection])?

    init(bucket: @escaping (Date) -> DateBucket = { DateBucket(for: $0) }) {
        self.bucket = bucket
    }

    func sections(of results: ScreenshotResults?) -> [ScreenshotSection] {
        guard let results, !results.images.isEmpty else { return [] }
        if let kept, kept.query == results.query, kept.images == results.images { return kept.sections }
        let sections = group(results)
        kept = (results.query, results.images, sections)
        return sections
    }

    /// Yesterday's sections are wrong today, even when no image changed.
    func invalidate() { kept = nil }

    private func group(_ results: ScreenshotResults) -> [ScreenshotSection] {
        let images = results.images
        guard results.query.isEmpty else {
            return [ScreenshotSection(id: 0, title: String(localized: "Results"), images: images[...])]
        }
        var sections: [ScreenshotSection] = []
        var start = 0
        var current = bucket(images[0].createdAt)
        for index in images.indices.dropFirst() {
            let next = bucket(images[index].createdAt)
            guard next != current else { continue }
            sections.append(
                ScreenshotSection(id: sections.count, title: current.title, images: images[start..<index]))
            (start, current) = (index, next)
        }
        sections.append(ScreenshotSection(id: sections.count, title: current.title, images: images[start...]))
        return sections
    }
}
