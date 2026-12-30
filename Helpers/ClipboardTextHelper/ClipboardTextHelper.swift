import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
nonisolated enum ClipboardTextHelper {
    static func main() async {
        if CommandLine.arguments.count == 5, CommandLine.arguments[1] == "thumbnail" {
            exit(writeThumbnail() ? 0 : 1)
        }
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "qr" {
            exit(await writeQRCodes() ? 0 : 1)
        }
        guard CommandLine.arguments.count == 3,
            ["image", "pdf"].contains(CommandLine.arguments[1])
        else { exit(2) }
        do {
            let text = try await ClipboardTextExtractor.extract(
                at: URL(fileURLWithPath: CommandLine.arguments[2]),
                isPDF: CommandLine.arguments[1] == "pdf")
            try FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
        } catch {
            exit(1)
        }
    }

    /// `qr <image>`: a JSON array, since what a QR code holds can span lines.
    private static func writeQRCodes() async -> Bool {
        let image = URL(fileURLWithPath: CommandLine.arguments[2])
        guard let codes = try? await ClipboardQRCodeReader.read(at: image),
            let output = try? JSONEncoder().encode(codes)
        else { return false }
        return (try? FileHandle.standardOutput.write(contentsOf: output)) != nil
    }

    /// `thumbnail <source> <copy> <edge>`: the full-size decode's memory leaves with this process.
    private static func writeThumbnail() -> Bool {
        let source = URL(fileURLWithPath: CommandLine.arguments[2])
        let copy = URL(fileURLWithPath: CommandLine.arguments[3])
        guard let edge = Int(CommandLine.arguments[4]),
            let image = CGImageSourceCreateWithURL(source as CFURL, nil),
            let decoded = CGImageSourceCreateThumbnailAtIndex(
                image, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: edge
                ] as CFDictionary)
        else { return false }
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data, UTType.png.identifier as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(destination, decoded, nil)
        guard CGImageDestinationFinalize(destination) else { return false }
        var folder = copy.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        return (try? (data as Data).write(to: copy, options: .atomic)) != nil
    }
}
