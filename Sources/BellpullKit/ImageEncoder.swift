import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct ImageEncoder: Sendable {
    typealias Failure = ImageModificationCommand.Failure
    let assets: URL
    let tools: [URL]
    public init(assets: URL, tools: [URL] = [URL(filePath: "/opt/homebrew/bin"), URL(filePath: "/usr/local/bin")]) {
        self.assets = assets
        self.tools = tools
    }

    public static func type(_ format: String) -> String? {
        switch format {
        case "avif": "public.avif"
        case "heif": "public.heic"
        case "heics": "public.heics"
        case "jp2": "public.jpeg-2000"
        default: UTType(filenameExtension: format)?.identifier
        }
    }

    public static var formats: [String] {
        let writers = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return ["astc", "avif", "bmp", "exr", "gif", "heic", "heics", "icns", "ico", "jpeg", "jp2", "jxl",
                "ktx", "pbm", "pdf", "png", "psd", "pvr", "tga", "tiff", "webp", "svg"].filter {
            ["webp", "svg", "jxl", "pdf"].contains($0) || writers.contains(type($0) ?? "")
        }
    }

    public static func encode(_ image: CGImage, format: String, quality: Double? = nil) throws -> Data {
        let data = NSMutableData()
        if format == "pdf" {
            var page = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &page, nil)
            else { throw Failure.encoding }
            context.beginPDFPage(nil)
            context.draw(image, in: page)
            context.endPDFPage()
            context.closePDF()
            return data as Data
        }
        guard let type = type(format),
              let dest = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else { throw Failure.unsupported }
        var options = [CFString: Any]()
        if let quality { options[kCGImageDestinationLossyCompressionQuality] = quality }
        CGImageDestinationAddImage(dest, image, options as CFDictionary)
        guard CGImageDestinationFinalize(dest), data.length > 0 else { throw Failure.encoding }
        return data as Data
    }

    public func process(_ input: ImageBatch.Input, command: ImageModificationCommand,
                        arguments: [String: String]) async throws -> ImageBatch.Output {
        try Task.checkCancellation()
        let ext = Self.sourceFormat(input)
        var format = command == .convert ? arguments["format"] ?? "" : ext
        if command == .create || (command == .background && (arguments["preserveFormat"] == "false" ||
            (arguments["bgcolor"] ?? "").isEmpty && !["png", "webp", "tiff", "tif"].contains(ext))) { format = "png" }
        if ext == "svg" { try Self.checkSVG(input.data) }
        if command == .optimize && ext == "svg" {
            let bytes = try await external(input.data, format: "svg", command: "svgo", options: ["-i", "input.svg", "-o", "output.svg"])
            return .init(data: bytes, format: format)
        }
        guard Self.formats.contains(format) || ["jpg", "tif", "heif"].contains(format) else { throw Failure.unsupported }
        if ["pdf", "svg"].contains(ext), command != .convert { format = "png" }
        let pixels = try await raster(input)
        let image = try command.render(pixels, arguments: arguments)
        let lossless = arguments["useLosslessConversion"] == "true"
        var quality: Double? = lossless ? 1 : nil
        if command == .optimize {
            guard let n = Double(arguments["optimizationFactor"] ?? "50"), (0...100).contains(n) else { throw Failure.invalid }
            quality = max(0.01, 1 - n / 100)
        }
        let data: Data
        switch format {
        case "webp":
            let opts = lossless ? ["-lossless"] : quality.map { ["-q", String(Int($0 * 100))] } ?? []
            data = try await external(Self.encode(image, format: "png"), format: format, command: "cwebp",
                                      options: opts + ["input.png", "-o", "output.webp"])
        case "jxl":
            let opts = lossless ? ["-d", "0"] : quality.map { ["-q", String(Int($0 * 100))] } ?? []
            data = try await external(Self.encode(image, format: "png"), format: format, command: "cjxl",
                                      options: ["input.png", "output.jxl"] + opts)
        case "svg":
            guard command == .convert else { throw Failure.unsupported }
            data = try await external(Self.encode(image, format: "bmp"), format: format, command: "potrace",
                                      options: ["-s", "input.bmp", "-o", "output.svg"])
        default:
            data = try Self.encode(image, format: format, quality: quality)
        }
        try Task.checkCancellation()
        if command == .optimize, format == ext, data.count >= input.data.count { return .init(data: input.data, format: ext) }
        return .init(data: data, format: format)
    }

    private static func sourceFormat(_ input: ImageBatch.Input) -> String {
        if let file = input.file { return file.pathExtension.lowercased() }
        // Clipboard SVG has no filename. Validate the XML root before invoking any tool.
        if input.data.drop(while: { [9, 10, 13, 32, 239, 187, 191].contains($0) }).first == 60 { return "svg" }
        if input.data.starts(with: Data("%PDF-".utf8)) { return "pdf" }
        return "png"
    }

    private static func checkSVG(_ data: Data) throws {
        guard let text = String(data: data, encoding: .utf8) else { throw Failure.decoding }
        guard text.range(of: "<!ENTITY", options: .caseInsensitive) == nil else { throw Failure.unsupported }
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        let validator = SVGValidator()
        parser.delegate = validator
        let valid = parser.parse()
        if let issue = validator.issue { throw issue }
        guard valid, validator.foundRoot, parser.parserError == nil else { throw Failure.decoding }
    }

    public func raster(_ input: ImageBatch.Input) async throws -> Data {
        if Self.sourceFormat(input) == "svg" {
            try Self.checkSVG(input.data)
            return try await external(input.data, format: "png", command: "sips",
                options: ["-s", "format", "png", "input.svg", "--out", "output.png"])
        }
        if input.data.starts(with: Data("%PDF-".utf8)) {
            return try Self.encode(ImageModificationCommand.rasterPDF(input.data), format: "png")
        }
        return input.data
    }

    private func external(_ bytes: Data, format: String, command: String, options: [String]) async throws -> Data {
        let fm = FileManager.default
        let executable: URL
        let source: String
        switch command {
        case "sips":
            executable = URL(filePath: "/usr/bin/sips")
            source = "input.svg"
        case "cwebp":
            #if arch(arm64)
            executable = assets.appending(path: "webp/arm/cwebp")
            #else
            executable = assets.appending(path: "webp/x86/cwebp")
            #endif
            source = "input.png"
        case "potrace":
            executable = assets.appending(path: "potrace/potrace")
            source = "input.bmp"
        default:
            guard let tool = tools.map({ $0.appending(path: command) }).first(where: { fm.isExecutableFile(atPath: $0.path) })
            else { throw Failure.tool }
            executable = tool
            source = command == "svgo" ? "input.svg" : "input.png"
        }
        guard fm.isExecutableFile(atPath: executable.path) else { throw Failure.tool }
        let dir = fm.temporaryDirectory.appending(path: UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: dir) }
        try bytes.write(to: dir.appending(path: source), options: .withoutOverwriting)
        let task = Process()
        task.executableURL = executable
        task.currentDirectoryURL = dir
        task.arguments = options
        task.environment = ["HOME": dir.path, "PATH": (tools.map(\.path) + ["/usr/bin", "/bin"]).joined(separator: ":")]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try Task.checkCancellation()
        try task.run()
        await withTaskCancellationHandler {
            task.waitUntilExit()
        } onCancel: {
            if task.isRunning { task.terminate() }
        }
        try Task.checkCancellation()
        guard task.terminationStatus == 0 else { throw Failure.encoding }
        let result = try Data(contentsOf: dir.appending(path: "output." + format))
        guard !result.isEmpty else { throw Failure.encoding }
        if format == "svg" {
            guard String(data: result, encoding: .utf8)?.contains("<svg") == true else { throw Failure.encoding }
        } else {
            guard let src = CGImageSourceCreateWithData(result as CFData, nil), CGImageSourceGetCount(src) == 1,
                  CGImageSourceCreateImageAtIndex(src, 0, nil) != nil else { throw Failure.encoding }
        }
        return result
    }
}

private final class SVGValidator: NSObject, XMLParserDelegate {
    var foundRoot = false
    var issue: ImageModificationCommand.Failure?

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributesDict: [String: String]) {
        let element = elementName.lowercased()
        if !foundRoot && element != "svg" || element == "script" { issue = .unsupported }
        foundRoot = true
        if ["animate", "animatetransform", "animatemotion", "animatecolor", "set", "discard"].contains(element) {
            issue = .multiple
        }
        if attributesDict["style"]?.lowercased().contains("animation") == true { issue = .multiple }
        if issue != nil { parser.abortParsing() }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if string.lowercased().contains("@keyframes") { issue = .multiple; parser.abortParsing() }
    }
}
