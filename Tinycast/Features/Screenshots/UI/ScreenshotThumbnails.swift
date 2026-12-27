import AppKit

/// `FilePreviewThumbnail` keeps pictures by path and size; this notices when the file was rewritten.
@MainActor
final class ScreenshotThumbnails {
    /// Which version of each file the kept picture shows.
    private var versions: [URL: Date] = [:]
    private let render: Render

    typealias Render = @MainActor (URL, CGFloat) async -> NSImage?

    init(render: @escaping Render = { await FilePreviewThumbnail.loadAsync($0, maxPixel: $1) }) {
        self.render = render
    }

    func cached(_ image: ScreenshotImage, maxPixel: CGFloat) -> NSImage? {
        guard versions[image.url] == image.modifiedAt else { return nil }
        return FilePreviewThumbnail.cached(image.url, maxPixel: maxPixel)
    }

    func load(_ image: ScreenshotImage, maxPixel: CGFloat) async -> NSImage? {
        if versions[image.url] != image.modifiedAt {
            versions[image.url] = image.modifiedAt
            dropPicture(of: image.url, maxPixel: maxPixel)
        }
        let picture = await render(image.url, maxPixel)
        // A slow render of the old file lands after the new one's and would take its place.
        guard versions[image.url] == image.modifiedAt else {
            dropPicture(of: image.url, maxPixel: maxPixel)
            return nil
        }
        return picture
    }

    /// The cache drops no single picture; the tiles on screen hold theirs, so none of them blinks.
    private func dropPicture(of url: URL, maxPixel: CGFloat) {
        guard FilePreviewThumbnail.cached(url, maxPixel: maxPixel) != nil else { return }
        FilePreviewThumbnail.purgePreviews()
    }
}
