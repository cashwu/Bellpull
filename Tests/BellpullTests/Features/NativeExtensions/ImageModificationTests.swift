import AppKit
import BellpullKit
import Foundation
import Testing
@testable import Bellpull

struct ImageModificationTests {
    // E21
    @Test func batchDelivery() throws {
        let scratch = try ScratchDirectory()
        let dir = scratch.url
        let a = dir.appending(path: "a.png")
        let b = dir.appending(path: "b.png")
        let c = dir.appending(path: "a.webp")
        let old = Data([1]), new = Data([2])
        for file in [a, b, c] { try old.write(to: file) }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: a.path)
        let batch = try [a, b].map { try ImageBatch.Input(file: $0) }
        let png = ImageBatch.Output(data: new, format: "png")
        var checks = 0
        #expect(throws: CancellationError.self) {
            try ImageBatch.save(batch, [png, png], folder: nil, replace: true) {
                checks += 1
                if checks == 4 { throw CancellationError() }
            }
        }
        #expect(try Data(contentsOf: a) == old)
        #expect(try Data(contentsOf: b) == old)
        let converted = try ImageBatch.save(Array(batch.prefix(1)), [.init(data: new, format: "webp")], folder: nil, replace: true) {}
        #expect(converted.first?.lastPathComponent == "a-2.webp")
        #expect(try Data(contentsOf: c) == old)
        #expect(try Data(contentsOf: a) == old)
        let saved = try ImageBatch.save(batch, [png, png], folder: nil, replace: true) {}
        #expect(saved == [a, b])
        let attrs = try FileManager.default.attributesOfItem(atPath: a.path)
        #expect(attrs[.posixPermissions] as? Int == 0o600)
        #expect(try Data(contentsOf: a) == new)
        #expect(try Data(contentsOf: dir.appending(path: "a-backup.png")) == old)
        #expect(throws: (any Error).self) {
            try ImageBatch.save(batch, [png, png], folder: nil, replace: true) {}
        }
    }
}

import CoreImage
import ImageIO

extension ImageModificationTests {
    // E18
    @MainActor @Test func independentApproval() async throws {
        let scratch = try ScratchDirectory()
        let defaults = try ScratchDefaults("image-native")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: scratch.url), bundled: .app,
            locations: RaycastExtensionLocations(root: scratch.url), temporaryDirectory: scratch.url,
            defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: scratch.url) { _ in "unused" }
        manager.syncNativeApprovals(store)
        let url = try #require(URL(string: "raycast://extensions/HelloImSteven/sips/convert"))
        let link = try #require(RaycastExtensionDeepLink.parse(url: url))
        #expect(manager.resolve(link) == nil)
        try store.approveImage(true)
        store.reload()
        manager.syncNativeApprovals(store)
        let owner = try #require(manager.extensionNamed("sips"))
        #expect(manager.resolve(link)?.1.name == "convert")
        let preferences = manager.storage.resolvedPreferences(extension: "sips", schemas: owner.manifest.preferences)
        #expect(preferences["imageResultHandling"] == .string("saveInContainingFolder"))
        #expect(Set(owner.manifest.commands.map(\.name)) == Set(ImageModificationCommand.allCases.map(\.rawValue)))
        let create = try #require(owner.command(named: "create-image"))
        await manager.run(owner, command: create)
        let deadline = ContinuousClock.now + .seconds(5)
        while manager.state == .launching && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        guard case .rendered(let tree) = manager.state else {
            Issue.record("Missing native size choices")
            return
        }
        let screen = RaycastExtensionScreen(tree: tree, query: "")
        #expect(screen.items.contains { $0.node.string("title") == "512 × 512" })
        await manager.run(owner, command: create, launchContext: ["imageWidth": .number(512), "imageHeight": .number(256)])
        let end = ContinuousClock.now + .seconds(6)
        while manager.state == .launching && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
        guard case .rendered(let patterns) = manager.state else { Issue.record("No patterns"); return }
        #expect(RaycastExtensionScreen(tree: patterns, query: "").items.count == ImageModificationCommand.patterns.count)
        try store.approveImage(false)
        store.reload()
        manager.syncNativeApprovals(store)
        #expect(manager.extensionNamed("sips") == nil)
        #expect(manager.state == .idle)
    }

    // E19
    @Test func transforms() throws {
        let ctx = CIContext()
        let bounds = CGRect(x: 0, y: 0, width: 6, height: 4)
        let source = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 2, height: 2))
            .composited(over: CIImage(color: .blue).cropped(to: bounds))
        let png = try #require(ctx.pngRepresentation(of: source, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()))
        func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: 4)
            ctx.render(CIImage(cgImage: image), toBitmap: &bytes, rowBytes: 4,
                       bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            return bytes
        }
        func render(_ command: ImageModificationCommand, _ args: [String: String] = [:]) throws -> CGImage {
            try command.render(png, arguments: args)
        }
        #expect(try pixel(render(.horizontal), 5, 0)[0] > 240)
        #expect(try pixel(render(.vertical), 0, 3)[0] > 240)
        let rotated = try render(.rotate, ["angle": "(π+pi)/4", "rotationUnit": "radians"])
        #expect(rotated.width == 4 && rotated.height == 6)
        #expect(pixel(rotated, 0, 5)[0] > 240)
        #expect(try render(.resize, ["width": "12"]).height == 8)
        #expect(try render(.scale, ["scaleFactor": "0.5"]).width == 3)
        #expect(try render(.pad, ["amount": "4"]).width == 10)
        #expect(try pixel(render(.filter, ["filter": "CIColorInvert"]), 0, 0)[1] > 240)
        #expect(throws: ImageModificationCommand.Failure.invalid) { try render(.rotate, ["angle": "1/0"]) }
        #expect(throws: ImageModificationCommand.Failure.invalid) { try render(.scale, ["scaleFactor": "-1"]) }
        for pattern in ImageModificationCommand.patterns {
            let image = try render(.create, ["pattern": pattern, "width": "128", "height": "64"])
            #expect(image.width == 128 && image.height == 64)
        }
    }

    // E20
    @Test func conversions() async throws {
        let folder = try #require(RaycastBundledExtensions.app.imageModification?.directory)
        let encoder = ImageEncoder(assets: folder.appending(path: "assets"), tools: [])
        let cg = try ImageModificationCommand.create.render(Data(), arguments: ["pattern": "Solid", "width": "64", "height": "64"])
        let heic = try ImageEncoder.encode(cg, format: "heic")
        let input = ImageBatch.Input(data: heic)
        let result = try await encoder.process(input, command: .convert, arguments: ["format": "webp"])
        #expect(result.data.prefix(4) == Data("RIFF".utf8))
        let decoded = try ImageModificationCommand.strip.render(result.data, arguments: [:])
        #expect(decoded.width == 64 && decoded.height == 64)
        await #expect(throws: ImageModificationCommand.Failure.tool) {
            try await encoder.process(input, command: .convert, arguments: ["format": "jxl"])
        }
        let data = NSMutableData()
        let gif = try #require(CGImageDestinationCreateWithData(data, "com.compuserve.gif" as CFString, 2, nil))
        CGImageDestinationAddImage(gif, cg, nil)
        CGImageDestinationAddImage(gif, cg, nil)
        try #require(CGImageDestinationFinalize(gif))
        #expect(throws: ImageModificationCommand.Failure.multiple) {
            try ImageModificationCommand.strip.render(data as Data, arguments: [:])
        }
    }
}

extension ImageModificationTests {
    @MainActor @Test func isolatedOutputsE21() async throws {
        let scratch = try ScratchDirectory()
        let dir = scratch.url
        let defaults = try ScratchDefaults("image-outputs")
        let manager = RaycastExtensionManager(
            clipboardStore: ClipboardStore(directory: dir), bundled: .app,
            locations: RaycastExtensionLocations(root: dir), temporaryDirectory: dir, defaults: defaults.defaults)
        defer { manager.prepareForTermination() }
        let store = NativeExtensionStore(root: dir) { _ in "unused" }
        try store.approveImage(true)
        manager.syncNativeApprovals(store)
        let owner = try #require(manager.extensionNamed("sips"))
        let file = dir.appending(path: "source.png")
        let downloads = dir.appending(path: "Downloads"), desktop = dir.appending(path: "Desktop")
        for folder in [downloads, desktop] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let image = try ImageModificationCommand.create.render(Data(), arguments: ["width": "64", "height": "32", "pattern": "Solid"])
        let bytes = try ImageEncoder.encode(image, format: "png")
        try bytes.write(to: file)
        var copies = [ImageBatch.Output]()
        var preview = [URL]()
        var confirmations = [Int]()
        manager.imageEnvironment = ImageEnvironment(selected: { [file] }, clipboard: { .images([bytes]) }, copy: { copies = $0 },
            preview: { preview = $0 }, confirm: { confirmations.append($0); return false },
            downloads: downloads, desktop: desktop, temporary: dir)
        func run(_ mode: String) async throws {
            manager.storage.setPreference(extension: "sips", key: "imageResultHandling", value: .string(mode))
            let command = try #require(owner.command(named: "rotate"))
            await manager.run(owner, command: command, arguments: ["angle": "90"])
            let end = ContinuousClock.now + .seconds(5)
            while manager.state == .launching && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
            try #require(manager.state == .finished || manager.state == .idle)
        }
        manager.storage.setPreference(extension: "sips", key: "hiddenFilters", value: .string("Distortion, Gaussian Blur"))
        manager.storage.setPreference(extension: "sips", key: "showPreviews", value: .bool(false))
        let filter = try #require(owner.command(named: "apply-filter"))
        await manager.run(owner, command: filter)
        let end = ContinuousClock.now + .seconds(5)
        while manager.state == .launching && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
        guard case .rendered(let tree) = manager.state else { Issue.record("Missing filters"); return }
        #expect(RaycastExtensionScreen(tree: tree, query: "").items.count == ImageModificationCommand.filters.filter { CIFilter(name: $0.id) != nil }.count - 13)
        manager.storage.setPreference(extension: "sips", key: "imageResultHandling", value: .string("copyToClipboard"))
        let convert = try #require(owner.command(named: "convert"))
        await manager.run(owner, command: convert, launchContext: ["convertTo": .string("JPEG")])
        let deadline = ContinuousClock.now + .seconds(5)
        while manager.state == .launching && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(copies.first?.format == "jpeg")
        copies = []
        try await run("saveInContainingFolder")
        try await run("saveToDownloads")
        try await run("saveToDesktop")
        try await run("openInPreview")
        let shown = try #require(preview.first)
        for url in [dir.appending(path: "source-2.png"), downloads.appending(path: "source.png"),
                    desktop.appending(path: "source.png"), shown] {
            #expect(try ImageModificationCommand.strip.render(Data(contentsOf: url), arguments: [:]).width == 32)
        }
        try await run("replaceOriginal")
        #expect(confirmations == [1])
        #expect(try Data(contentsOf: file) == bytes)
        manager.storage.setPreference(extension: "sips", key: "inputMethod", value: .string("Clipboard"))
        try await run("copyToClipboard")
        #expect(copies.count == 1)
        manager.imageEnvironment?.clipboard = { .images([bytes, bytes]) }
        try await run("copyToClipboard")
        #expect(copies.count == 2)
        manager.imageEnvironment?.clipboard = { .files([file]) }
        try await run("copyToClipboard")
        #expect(copies.count == 1)
        manager.imageEnvironment?.clipboard = { .images([bytes]) }
        try await run("replaceOriginal")
        #expect(try ImageModificationCommand.strip.render(Data(contentsOf: downloads.appending(path: "Image.png")), arguments: [:]).width == 32)
        #expect(confirmations == [1])
        manager.storage.setPreference(extension: "sips", key: "inputMethod", value: .string("Finder"))
        manager.imageEnvironment?.confirm = { _ in true }
        try await run("replaceOriginal")
        #expect(try Data(contentsOf: dir.appending(path: "source-backup.png")) == bytes)
        let changed = try Data(contentsOf: file)
        #expect(try ImageModificationCommand.strip.render(changed, arguments: [:]).width == 32)
        manager.imageEnvironment?.confirm = { _ in
            try? store.approveImage(false)
            manager.syncNativeApprovals(store)
            return true
        }
        try await run("replaceOriginal")
        #expect(!store.canRunImage())
        #expect(try Data(contentsOf: file) == changed)
    }
}

extension ImageModificationTests {
    @Test func transparencyAndMetadataE19() async throws {
        let ctx = CIContext()
        let base = CIImage(color: .clear).cropped(to: CGRect(x: 0, y: 0, width: 256, height: 256))
        let shape = CIImage(color: .red).cropped(to: CGRect(x: 40, y: 35, width: 150, height: 180)).composited(over: base)
        let png = try #require(ctx.pngRepresentation(of: shape, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()))
        let flat = try ImageModificationCommand.alpha.render(png, arguments: ["bgcolor": "#FFFFFF"])
        #expect(flat.alphaInfo == .noneSkipLast)
        for color in ["Red", "#FFF", "#FF0000FF", ""] {
            #expect(throws: Never.self) { try ImageModificationCommand.alpha.render(png, arguments: ["bgcolor": color]) }
        }
        let subject = try ImageModificationCommand.background.render(png, arguments: ["crop": "false", "bgcolor": "#00FF00"])
        #expect(subject.width == 256 && subject.height == 256)
        func corner(_ cg: CGImage) -> [UInt8] {
            var rgba = [UInt8](repeating: 0, count: 4)
            ctx.render(CIImage(cgImage: cg), toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            return rgba
        }
        #expect(corner(subject) == [0, 255, 0, 255])
        let red = try ImageModificationCommand.alpha.render(png, arguments: ["bgcolor": "Red"])
        #expect(corner(red) == [255, 0, 0, 255])
        let cropped = try ImageModificationCommand.background.render(png, arguments: [:])
        #expect(cropped.width < 256 && cropped.height < 256)
        let data = NSMutableData()
        let jpeg = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        let props = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "Fixture"]]
        CGImageDestinationAddImage(jpeg, flat, props as CFDictionary)
        try #require(CGImageDestinationFinalize(jpeg))
        func comment(_ data: Data) throws -> String? {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            return (metadata?[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifUserComment] as? String
        }
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "source.jpg")
        try data.write(to: file)
        let input = try ImageBatch.Input(file: file)
        #expect(try comment(input.data) == "Fixture")
        let encoder = ImageEncoder(assets: scratch.url, tools: [])
        let stripped = try await encoder.process(input, command: .strip, arguments: [:])
        #expect(try comment(stripped.data) == nil)
        let optimized = try await encoder.process(input, command: .optimize, arguments: ["optimizationFactor": "70"])
        #expect(optimized.data.count < input.data.count)
        let highQuality = try await encoder.process(input, command: .optimize, arguments: ["optimizationFactor": "0"])
        #expect(optimized.data.count < highQuality.data.count)
        #expect(try ImageModificationCommand.strip.render(optimized.data, arguments: [:]).width == 256)
    }

    @Test func vectorConversionE20() async throws {
        let scratch = try ScratchDirectory()
        let encoder = ImageEncoder(assets: scratch.url, tools: [])
        let svg = scratch.url.appending(path: "shape.svg")
        let text = #"<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="red"/></svg>"#
        try Data(text.utf8).write(to: svg)
        let output = try await encoder.process(.init(file: svg), command: .convert, arguments: ["format": "png"])
        #expect(try ImageModificationCommand.strip.render(output.data, arguments: [:]).width == 32)
        await #expect(throws: ImageModificationCommand.Failure.tool) {
            try await encoder.process(.init(file: svg), command: .optimize, arguments: [:])
        }
        let unsafe = scratch.url.appending(path: "unsafe.svg")
        try Data(text.replacing("<rect", with: "<script/> <rect").utf8).write(to: unsafe)
        await #expect(throws: ImageModificationCommand.Failure.unsupported) {
            try await encoder.process(.init(file: unsafe), command: .convert, arguments: ["format": "png"])
        }
        let rotated = try await encoder.process(.init(file: svg), command: .rotate, arguments: ["angle": "90"])
        #expect(rotated.format == "png")
        let bytes = NSMutableData()
        var rect = CGRect(x: 0, y: 0, width: 32, height: 32)
        let consumer = try #require(CGDataConsumer(data: bytes))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &rect, nil))
        for _ in 0..<2 {
            context.beginPDFPage(nil)
            context.fill(rect)
            context.endPDFPage()
        }
        context.closePDF()
        #expect(throws: ImageModificationCommand.Failure.multiple) {
            try ImageModificationCommand.rasterPDF(bytes as Data)
        }
    }
}

extension ImageModificationTests {
    @Test(arguments: [32, 100, 1024]) func patternPixels(side: Int) throws {
        let ctx = CIContext()
        for name in ["Lenticular Halo", "Star Shine", "Checkerboard"] {
            let image = try ImageModificationCommand.create.render(Data(), arguments: ["width": String(side), "height": String(side), "pattern": name])
            var pixels = [UInt32](repeating: 0, count: side * side)
            ctx.render(CIImage(cgImage: image), toBitmap: &pixels, rowBytes: side * 4,
                       bounds: CGRect(x: 0, y: 0, width: side, height: side), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            #expect(Set(pixels).count > 1, "\(name)")
        }
    }
}

extension ImageModificationTests {
    @MainActor @Test func isolatedClipboard() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let items = [Data([1]), Data([2])].map { data in
            let item = NSPasteboardItem()
            item.setData(data, forType: .png)
            return item
        }
        try #require(board.writeObjects(items))
        guard case .images(let images) = try ImageEnvironment.contents(of: board) else { Issue.record("Missing images"); return }
        #expect(images == [Data([1]), Data([2])])
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "image.heic")
        PasteboardFiles.write(file, to: board)
        guard case .files(let files) = try ImageEnvironment.contents(of: board) else { Issue.record("Missing file"); return }
        #expect(files == [file])
    }
}

extension ImageModificationTests {
    @Test func stagedSnapshotsE21() throws {
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "test.png")
        let original = Data(repeating: 1, count: 512 * 1024)
        try original.write(to: file)
        let input = try ImageBatch.Input(file: file)
        let staged = try ImageBatch.Output(data: original, format: "png").staged()
        try Data([2]).write(to: file)
        #expect(staged.data == original)
        #expect(input.data == original)
        #expect(throws: (any Error).self) { try ImageBatch.save([input], [staged], folder: nil, replace: true) {} }
        #expect(try Data(contentsOf: file) == Data([2]))
    }
}

extension ImageModificationTests {
    @Test func sourcePermissions() throws {
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "source.png")
        try Data([1]).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o664], ofItemAtPath: file.path)
        let input = try ImageBatch.Input(file: file)
        for format in ["webp", "png"] {
            let urls = try ImageBatch.save([input], [.init(data: Data([2]), format: format)], folder: nil, replace: true) {}
            let output = try #require(urls.first)
            let attrs = try FileManager.default.attributesOfItem(atPath: output.path)
            #expect(attrs[.posixPermissions] as? Int == 0o664)
        }
    }

    @Test func invalidFrameCount() {
        for bytes in [Data(), Data("hello".utf8), Data([137, 80, 78, 71])] {
            #expect(throws: ImageModificationCommand.Failure.decoding) {
                try ImageModificationCommand.strip.render(bytes, arguments: [:])
            }
        }
    }

    @Test func singleFrameHEICS() async throws {
        let encoder = ImageEncoder(assets: .temporaryDirectory)
        let generator = try ImageModificationCommand.create.render(Data(), arguments: ["width":"64", "height":"64", "pattern":"Solid"])
        let png = try ImageEncoder.encode(generator, format: "png")
        let available = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        #expect(ImageEncoder.formats.contains("heics") == available.contains("public.heics"))
        guard available.contains("public.heics") else { return }
        let output = try await encoder.process(.init(data: png), command: .convert, arguments: ["format": "heics"])
        let source = try #require(CGImageSourceCreateWithData(output.data as CFData, nil))
        #expect(CGImageSourceGetCount(source) == 1)
    }

    @MainActor @Test func clipboardRepresentations() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let svg = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="red"/></svg>"#.utf8)
        let item = NSPasteboardItem()
        item.setData(svg, forType: .init("public.svg-image"))
        let cg = try ImageModificationCommand.create.render(Data(), arguments: ["width": "64", "height": "64", "pattern": "Solid"])
        let png = try ImageEncoder.encode(cg, format: "png")
        item.setData(try ImageEncoder.encode(cg, format: "pdf"), forType: .pdf)
        item.setData(png, forType: .png)
        try #require(board.writeObjects([item]))
        guard case .images(let values) = try ImageEnvironment.contents(of: board) else { Issue.record("Missing image"); return }
        #expect(values == [png])
        let encoder = ImageEncoder(assets: .temporaryDirectory)
        let preferred = try await encoder.process(.init(data: try #require(values.first)), command: .convert, arguments: ["format": "png"])
        #expect(try ImageModificationCommand.strip.render(preferred.data, arguments: [:]).width == 64)
        board.clearContents()
        let vector = NSPasteboardItem()
        vector.setData(svg, forType: .init("public.svg-image"))
        try #require(board.writeObjects([vector]))
        guard case .images(let images) = try ImageEnvironment.contents(of: board) else { Issue.record("Missing SVG"); return }
        let converted = try await encoder.process(.init(data: try #require(images.first)), command: .convert, arguments: ["format": "png"])
        #expect(try ImageModificationCommand.strip.render(converted.data, arguments: [:]).width == 32)
    }
}

extension ImageModificationTests {
    @Test(arguments: ["heic", "jpeg", "png", "bmp", "pdf"])
    func truncatedImage(format: String) throws {
        let command = ImageModificationCommand.strip
        let image = try ImageModificationCommand.create.render(Data(), arguments: [
            "pattern": "Random", "width": "320", "height": "256"
        ])
        let bytes = try ImageEncoder.encode(image, format: format)
        #expect(try command.render(bytes, arguments: [:]).width == 320)
        for length in [33, bytes.count / 2, bytes.count * 99 / 100] {
            #expect(throws: ImageModificationCommand.Failure.decoding) {
                try command.render(Data(bytes.prefix(length)), arguments: [:])
            }
        }
    }
}

extension ImageModificationTests {
    @Test(arguments: ["jp2", "jxl", "ico", "icns"])
    func truncatedContainer(format: String) throws {
        let bytes: Data
        if format == "jxl" {
            // Synthetic 64 × 64 image encoded with cjxl, independent of installed tools.
            bytes = try #require(Data(base64Encoded: "AAAADEpYTCANCocKAAAAFGZ0eXBqeGwgAAAAAGp4bCAAAAATanhscAAAAAD/Ck9AQHEhAAAATWJyb2JFeGlmG2sAAASqdnvdQ5xgAk1T/AQRJfo6OcGrHvH6wFpUYJmFeYzlUWRi2JnM7k5oYKWQ6xARztYF/ov18HBpSdWoPAAAAADZYnJvYnhtbCAbngEAZHROX6OaXg8A1YnsAMjyFnK/fzY2Rf3JkpkJ5UdokixlSvQ8H9mSw1GJZB6z6dRd3pv+hYb+K6rsGtqvTiaIhEBQ7XuuNPS/3KHTjQnkcRInkQ4ghOoYp/LT9U2UMU41dMQjorNbhoakCZrGyg2bjnYOdqydToYs6kXwkEdeJA0hPW54sG0uUpB2widOoYC0EhROEvaBkPTybSySdt5tZ51SiTzs83wXdfIr4jnXeTYp9rQez0mbgeEbWqmEs7ySgYCsA5UIS9QBAAAANmp4bHCAAAABCAABAJAASygl1mFXUBAANWY/Bv0FYgAAJNcEEITX73O+BwwAZa5HCCZA"))
        } else {
            let image = try ImageModificationCommand.create.render(Data(), arguments: [
                "pattern": "Random", "width": "128", "height": "128"
            ])
            bytes = try ImageEncoder.encode(image, format: format)
        }
        let command = ImageModificationCommand.strip
        #expect(try command.render(bytes, arguments: [:]).width == (format == "jxl" ? 64 : 128))
        // The JXL fixture has a partial codestream before the metadata and final segment.
        let boundaries = format == "jxl" ? [51, 128, 345] : []
        for length in boundaries + [bytes.count / 2, bytes.count * 9 / 10, bytes.count - 1] {
            #expect(throws: ImageModificationCommand.Failure.decoding) {
                try command.render(Data(bytes.prefix(length)), arguments: [:])
            }
        }
    }

    @Test func incompleteDocuments() async throws {
        let image = try ImageModificationCommand.create.render(Data(), arguments: [
            "pattern": "Solid", "width": "64", "height": "64"
        ])
        var pdf = try ImageEncoder.encode(image, format: "pdf")
        pdf.append(Data("\n10 0 obj\n<< /Length 4096 >>\nstream\n".utf8))
        pdf.append(Data(repeating: 65, count: 2048))
        #expect(throws: ImageModificationCommand.Failure.decoding) { try ImageModificationCommand.rasterPDF(pdf) }
        let encoder = ImageEncoder(assets: .temporaryDirectory)
        await #expect(throws: ImageModificationCommand.Failure.decoding) {
            try await encoder.raster(.init(data: Data("<svg><rect".utf8)))
        }
    }
}

extension ImageModificationTests {
    @Test func staticOutputFormatsE20() async throws {
        #expect(!ImageEncoder.formats.contains("dds"))
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "sample.heif")
        let image = try ImageModificationCommand.create.render(Data(), arguments: [
            "pattern": "Linear Gradient", "width": "128", "height": "64"
        ])
        try ImageEncoder.encode(image, format: "heic").write(to: file)
        let encoder = ImageEncoder(assets: scratch.url)
        let input = try ImageBatch.Input(file: file)
        let output = try await encoder.process(input, command: .horizontal, arguments: [:])
        #expect(output.format == "heif")
        let source = try #require(CGImageSourceCreateWithData(output.data as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == "public.heic")
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.width == 128 && decoded.height == 64)
        await #expect(throws: ImageModificationCommand.Failure.unsupported) {
            try await encoder.process(input, command: .convert, arguments: ["format": "dds"])
        }
    }
}
