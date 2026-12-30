import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Finds every QR code in an image, small ones in a large screenshot included.
nonisolated enum ClipboardQRCodeReader {
    enum Failure: Error { case unreadable }

    private static let maximumFileBytes = 32_000_000
    private static let maximumPixels = 64_000_000.0
    /// Vision shrinks what it is given, which loses a small QR code in anything much larger.
    private static let regionSide = 2048
    /// Regions overlap by half, so a QR code up to that size lies whole inside at least one.
    private static let regionStep = regionSide / 2

    /// A QR code and where it lies, in pixels from the image's top left corner.
    private struct Code {
        let text: String?
        let frame: CGRect
    }

    /// What each QR code holds, in reading order and without repeats. Throws when none of the QR
    /// codes found holds text.
    static func read(at url: URL) async throws -> [String] {
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size <= maximumFileBytes, let image = decode(url)
        else { throw Failure.unreadable }
        var codes: [Code] = []
        for region in regions(width: image.width, height: image.height) {
            codes += try await detect(in: region, of: image)
        }
        let texts = inReadingOrder(codes).compactMap(\.text)
        if texts.isEmpty, !codes.isEmpty { throw Failure.unreadable }
        var seen: Set<String> = []
        return texts.filter { seen.insert($0).inserted }
    }

    private static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Double,
            let height = properties[kCGImagePropertyPixelHeight] as? Double,
            width > 0, height > 0
        else { return nil }
        let scale = min(1, sqrt(maximumPixels / width / height))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(max(width, height) * scale)),
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The whole image for the large QR codes, then full-size regions of a large one for the rest.
    private static func regions(width: Int, height: Int) -> [CGRect] {
        let whole = CGRect(x: 0, y: 0, width: width, height: height)
        guard max(width, height) > regionSide else { return [whole] }
        return [whole]
            + starts(along: height).flatMap { y in
                starts(along: width).map { x in
                    CGRect(x: x, y: y, width: regionSide, height: regionSide).intersection(whole)
                }
            }
    }

    private static func starts(along length: Int) -> StrideTo<Int> {
        stride(from: 0, to: max(1, length - regionStep), by: regionStep)
    }

    private static func detect(in region: CGRect, of image: CGImage) async throws -> [Code] {
        guard let drawn = draw(region, of: image) else { throw Failure.unreadable }
        var request = DetectBarcodesRequest()
        request.symbologies = [.qr]
        return try await request.perform(on: drawn).map { found in
            let frame = found.boundingBox.toImageCoordinates(region.size, origin: .upperLeft)
            return Code(text: found.payloadString, frame: frame.offsetBy(dx: region.minX, dy: region.minY))
        }
    }

    /// At most `regionSide` across, on gray: a black or white QR code without a background of its own
    /// stands out from it.
    private static func draw(_ region: CGRect, of image: CGImage) -> CGImage? {
        let scale = min(1, Double(regionSide) / max(region.width, region.height))
        let width = max(1, Int(region.width * scale))
        let height = max(1, Int(region.height * scale))
        guard let part = image.cropping(to: region),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(bounds)
        context.interpolationQuality = .high
        context.draw(part, in: bounds)
        return context.makeImage()
    }

    /// Splits the codes into rows, then each row into columns the same way, and so on. Two codes
    /// stacked beside a tall one stay in order, which comparing positions alone cannot do.
    private static func inReadingOrder(_ codes: [Code]) -> [Code] {
        guard codes.count > 1 else { return codes }
        let rows = groups(of: codes) { $0.minY..<$0.maxY }
        if rows.count > 1 { return rows.flatMap(inReadingOrder) }
        let columns = groups(of: codes) { $0.minX..<$0.maxX }
        if columns.count > 1 { return columns.flatMap(inReadingOrder) }
        return codes.sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
    }

    /// Codes share a group when their extents, directly or through another, overlap by more than half
    /// of the smaller one. Less than that is a tilted photo, where neighbouring rows overlap a little.
    private static func groups(
        of codes: [Code], along extent: (CGRect) -> Range<CGFloat>
    ) -> [[Code]] {
        func overlap(_ a: Code, _ b: Code) -> Bool {
            let (a, b) = (extent(a.frame), extent(b.frame))
            let shared = min(a.upperBound, b.upperBound) - max(a.lowerBound, b.lowerBound)
            return shared > min(a.upperBound - a.lowerBound, b.upperBound - b.lowerBound) / 2
        }
        var groups: [[Code]] = []
        for code in codes.sorted(by: { extent($0.frame).lowerBound < extent($1.frame).lowerBound }) {
            let joined = groups.indices.filter { groups[$0].contains { overlap($0, code) } }
            guard let first = joined.first else {
                groups.append([code])
                continue
            }
            for index in joined.dropFirst().reversed() { groups[first] += groups.remove(at: index) }
            groups[first].append(code)
        }
        return groups
    }
}
