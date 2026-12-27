import AppKit
import ImageIO
import UniformTypeIdentifiers

/// The one place that puts an image on a pasteboard: reads and converts off the main actor, then
/// checks cancellation, the file and the board again right before writing.
@MainActor
enum ScreenshotPasteboard {
    enum Outcome { case written, missing, superseded }

    static func write(_ url: URL, to pasteboard: NSPasteboard) async -> Outcome {
        let changeCount = pasteboard.changeCount
        let (png, exists) = await read(url)
        guard !Task.isCancelled, pasteboard.changeCount == changeCount else { return .superseded }
        guard exists else { return .missing }
        pasteboard.clearContents()
        pasteboard.declareTypes(png == nil ? [.fileURL] : [.png, .fileURL], owner: nil)
        if let png { pasteboard.setData(png, forType: .png) }
        pasteboard.setString(url.absoluteString, forType: .fileURL)
        return .written
    }

    /// Looks for the file last, off the main actor, as its volume may be slow to answer.
    @concurrent private static func read(_ url: URL) async -> (png: Data?, exists: Bool) {
        let data = try? ScreenshotScanner.withoutMaterializing { try Data(contentsOf: url) }
        let png = Task.isCancelled ? nil : data.flatMap(png)
        return (png, FileManager.default.fileExists(atPath: url.path))
    }

    /// Nil when nothing decodes the image; a PNG passes through untouched.
    private nonisolated static func png(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        if CGImageSourceGetType(source) as String? == UTType.png.identifier { return data }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard let image = upright(source, at: index) else { return nil }
        let output = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                output, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    /// Few apps honour an orientation tag inside a PNG, so the pixels themselves are turned.
    private nonisolated static func upright(_ source: CGImageSource, at index: Int) -> CGImage? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let orientation = properties?[kCGImagePropertyOrientation] as? Int ?? 1
        guard orientation != 1, let width = properties?[kCGImagePropertyPixelWidth] as? Int,
            let height = properties?[kCGImagePropertyPixelHeight] as? Int
        else { return CGImageSourceCreateImageAtIndex(source, index, nil) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height)
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }
}
