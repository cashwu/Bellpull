import AppKit
import BellpullKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct ImageEnvironment {
    var selected: @MainActor () throws -> [URL]
    enum Clipboard {
        case files([URL])
        case images([Data])
    }

    @MainActor static func contents(of board: NSPasteboard) throws -> Clipboard {
        let files = PasteboardFiles.urls(on: board)
        if !files.isEmpty { return .files(files) }
        guard let items = board.pasteboardItems, !items.isEmpty else { throw Failure.input }
        return .images(try items.map { item in
            let types = item.types.filter {
                guard let uti = UTType($0.rawValue) else { return false }
                return uti.conforms(to: .image) || uti.conforms(to: .pdf)
            }
            func priority(_ type: NSPasteboard.PasteboardType) -> Int {
                guard let uti = UTType(type.rawValue) else { return 3 }
                if uti.conforms(to: .svg) { return 2 }
                if uti.conforms(to: .pdf) { return 1 }
                return 0
            }
            for type in types.sorted(by: { priority($0) < priority($1) }) {
                if let data = item.data(forType: type) { return data }
            }
            throw Failure.input
        })
    }

    var clipboard: @MainActor () throws -> Clipboard
    var copy: @MainActor ([ImageBatch.Output]) throws -> Void
    var preview: @MainActor ([URL]) async throws -> Void
    var confirm: @MainActor (Int) async -> Bool
    var downloads: URL
    var desktop: URL
    var temporary: URL

    @MainActor static func live(confirm: @escaping @MainActor (Int) async -> Bool) -> Self {
        Self(selected: {
            let script = NSAppleScript(source: """
                tell application "Finder" to set chosen to (get selection as alias list)
                set paths to {}
                repeat with one in chosen
                    set end of paths to POSIX path of one
                end repeat
                return paths
                """)
            var error: NSDictionary?
            guard let result = script?.executeAndReturnError(&error), error == nil else { throw Failure.finder }
            return (0..<result.numberOfItems).compactMap { result.atIndex($0 + 1)?.stringValue }.map { URL(filePath: $0) }
        }, clipboard: {
            try contents(of: .general)
        }, copy: { outputs in
            let items = try outputs.map { output in
                let item = NSPasteboardItem()
                guard let type = ImageEncoder.type(output.format),
                      item.setData(output.data, forType: .init(type)) else { throw Failure.delivery }
                return item
            }
            NSPasteboard.general.clearContents()
            guard NSPasteboard.general.writeObjects(items) else { throw Failure.delivery }
        }, preview: { urls in
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview") else {
                throw Failure.delivery
            }
            _ = try await NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: .init())
        }, confirm: confirm, downloads: .downloadsDirectory, desktop: .desktopDirectory, temporary: .temporaryDirectory)
    }

    enum Failure: LocalizedError {
        case input, finder, delivery, source
        var errorDescription: String? {
            switch self {
            case .input: String(localized: "Select images in Finder or copy an image first.")
            case .finder: String(localized: "Check Finder automation access and try again.")
            case .delivery: String(localized: "Couldn’t deliver the processed images.")
            case .source: String(localized: "Choose Finder or Clipboard in Image Modification settings.")
            }
        }
    }
}

@MainActor final class ImageModificationSession {
    typealias Command = ImageModificationCommand
    typealias Node = RaycastRenderNode
    let grant: UUID
    let store: NativeExtensionStore
    let environment: ImageEnvironment
    let encoder: ImageEncoder
    let command: Command
    let update: (RaycastExtensionSessionState) -> Void
    private var options: [String: String]
    private var inputs = [ImageBatch.Input]()
    private var choices = [String]()
    private var generation = 0
    var work: Task<Void, Never>?

    init(store: NativeExtensionStore, grant: UUID, environment: ImageEnvironment, assets: URL, command: Command,
         options: [String: String], update: @escaping (RaycastExtensionSessionState) -> Void) {
        self.store = store
        self.grant = grant
        self.environment = environment
        encoder = ImageEncoder(assets: assets)
        self.command = command
        self.options = options
        self.update = update
    }

    private var valid: Bool { !Task.isCancelled && store.imageGrant == grant && store.canRunImage() }

    func start() {
        work = Task { [weak self] in
            guard let self, valid else { return }
            do {
                if command == .create {
                    inputs = [.init(data: Data())]
                    if options["width"] != nil || options["height"] != nil {
                        guard let w = Int(options["width"] ?? ""), let h = Int(options["height"] ?? ""),
                              (1...32768).contains(w), (1...32768).contains(h), w * h <= 100_000_000
                        else { throw Command.Failure.invalid }
                        if options["pattern"] != nil { try await deliver() }
                        else { try await showPatterns() }
                        return
                    }
                    let sizes = [1024, 512, 256, 128, 100, 64, 50, 32]
                    show(sizes.flatMap { w in sizes.map { h in "\(w) × \(h)" } })
                    return
                }
                switch options["inputMethod"] ?? "Finder" {
                case "Finder": inputs = try await Self.read(environment.selected())
                case "Clipboard":
                    switch try environment.clipboard() {
                    case .files(let urls): inputs = try await Self.read(urls)
                    case .images(let bytes): inputs = bytes.map { .init(data: $0) }
                    }
                default: throw ImageEnvironment.Failure.source
                }
                guard valid else { return }
                guard let first = inputs.first else { throw ImageEnvironment.Failure.input }
                if command == .convert {
                    let formats = ImageEncoder.formats.filter { options["show" + $0.uppercased()] != "false" }
                    if let target = options["format"] {
                        guard ImageEncoder.formats.contains(target) else { throw Command.Failure.unsupported }
                        if target == "jpeg", options["jpegExtension"] == "jpg" { options["format"] = "jpg" }
                        try await deliver()
                        return
                    }
                    let icon = try await Self.thumbnail(encoder.raster(first))
                    show(formats, icons: Array(repeating: icon, count: formats.count))
                } else if command == .filter {
                    let hidden = (options["hiddenFilters"] ?? "").lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                    let filters = Command.filters.filter { filter in
                        let aliases = [filter.id, filter.name, filter.category, Self.label(filter.id)]
                        return CIFilter(name: filter.id) != nil && !aliases.contains { hidden.contains($0.lowercased()) }
                    }.map(\.id)
                    let icons = options["showPreviews"] == "false" ? [] : try await Self.previews(filters, data: encoder.raster(first))
                    show(filters, icons: icons)
                } else {
                    try await deliver()
                }
            } catch { fail(error) }
        }
    }

    @concurrent private static func read(_ urls: [URL]) async throws -> [ImageBatch.Input] {
        try urls.map { url in
            try Task.checkCancellation()
            return try .init(file: url)
        }
    }

    private static func label(_ name: String) -> String {
        if name.hasPrefix("CI") { return CIFilter.localizedName(forFilterName: name) ?? name }
        if Command.patterns.contains(name) { return String(localized: String.LocalizationValue(name)) }
        return name.uppercased()
    }

    private func show(_ values: [String], icons: [String] = []) {
        guard valid else { return }
        guard !values.isEmpty else { return fail(Command.Failure.unsupported) }
        choices = values
        generation += 1
        let rows = values.enumerated().map { index, value in
            let id = 2 + index * 3
            let title = Self.label(value)
            let action = Node(id: id + 2, type: "Action", props: [
                "title": .string(title), "onAction": .handler("image:\(generation):\(index)")])
            var props: [String: RaycastRenderValue] = [
                "title": .string(title), "actions": .node(Node(id: id + 1, type: "ActionPanel", children: [action]))]
            if icons.indices.contains(index), !icons[index].isEmpty { props["icon"] = .string(icons[index]) }
            return Node(id: id, type: "List.Item", props: props)
        }
        update(.rendered(.init(root: Node(id: 1, type: "List", children: rows))))
    }

    private func showPatterns() async throws {
        let icons = options["generatePreviews"] == "false" ? [] : try await Self.previews(Command.patterns, data: nil)
        show(Command.patterns, icons: icons)
    }

    func dispatch(_ handler: String) {
        let parts = handler.split(separator: ":")
        guard valid, parts.count == 3, parts[0] == "image", Int(parts[1]) == generation,
              let index = Int(parts[2]), choices.indices.contains(index) else { return }
        let value = choices[index]
        choices = []
        update(.launching)
        work = Task { [weak self] in
            guard let self, valid else { return }
            do {
                switch command {
                case .create where options["width"] == nil:
                    let size = value.components(separatedBy: " × ")
                    options["width"] = size[0]
                    options["height"] = size[1]
                    try await showPatterns()
                    return
                case .create: options["pattern"] = value
                case .filter: options["filter"] = value
                case .convert: options["format"] = value == "jpeg" && options["jpegExtension"] == "jpg" ? "jpg" : value
                default: return
                }
                try await deliver()
            } catch { fail(error) }
        }
    }

    @concurrent private static func thumbnail(_ data: Data) async throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { throw Command.Failure.decoding }
        guard CGImageSourceGetCount(source) == 1 else { throw Command.Failure.multiple }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 96] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { throw Command.Failure.decoding }
        return "data:image/png;base64," + (try ImageEncoder.encode(image, format: "png")).base64EncodedString()
    }

    @concurrent private static func previews(_ values: [String], data: Data?) async throws -> [String] {
        var sample = Data()
        if let data {
            let uri = try await thumbnail(data)
            sample = Data(base64Encoded: String(uri.dropFirst("data:image/png;base64,".count))) ?? Data()
        }
        return try values.map { value in
            try Task.checkCancellation()
            let command = data == nil ? Command.create : .filter
            let args = ["width": "96", "height": "96", "filter": value, "pattern": value]
            guard let image = try? command.render(sample, arguments: args),
                  let bytes = try? ImageEncoder.encode(image, format: "png") else { return "" }
            return "data:image/png;base64," + bytes.base64EncodedString()
        }
    }

    @concurrent private static func process(_ encoder: ImageEncoder, _ input: ImageBatch.Input,
                                            _ command: Command, _ options: [String: String]) async throws -> ImageBatch.Output {
        try await encoder.process(input, command: command, arguments: options).staged()
    }

    private func deliver() async throws {
        let mode = options["imageResultHandling"] ?? "saveInContainingFolder"
        var outputs = [ImageBatch.Output]()
        for input in inputs {
            guard valid else { throw CancellationError() }
            outputs.append(try await Self.process(encoder, input, command, options))
        }
        guard valid else { throw CancellationError() }
        if mode == "copyToClipboard" {
            try environment.copy(outputs)
        } else {
            let folder: URL?
            switch mode {
            case "openInPreview": folder = environment.temporary.appending(path: UUID().uuidString)
            case "saveToDesktop": folder = environment.desktop
            case "saveToDownloads": folder = environment.downloads
            default: folder = inputs.first?.file == nil ? environment.downloads : nil
            }
            let replace = mode == "replaceOriginal" && folder == nil
            let count = zip(inputs, outputs).filter { $0.file?.pathExtension.lowercased() == $1.format }.count
            if replace && count > 0 {
                guard await environment.confirm(count), valid else { throw CancellationError() }
            }
            let files = try await Self.save(inputs, outputs, folder: folder, replace: replace,
                                            approval: store.imageApproval, grant: grant, temporary: mode == "openInPreview")
            guard valid else { throw CancellationError() }
            if mode == "openInPreview" { try await environment.preview(files) }
        }
        if valid { update(.finished) }
    }

    @concurrent private static func save(_ inputs: [ImageBatch.Input], _ outputs: [ImageBatch.Output], folder: URL?,
                                         replace: Bool, approval: URL, grant: UUID, temporary: Bool) async throws -> [URL] {
        if temporary, let folder {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        return try ImageBatch.save(inputs, outputs, folder: folder, replace: replace) {
            try Task.checkCancellation()
            guard (try? Data(contentsOf: approval)) == Data(grant.uuidString.utf8) else { throw CancellationError() }
        }
    }

    private func fail(_ error: Error) {
        guard valid else { return }
        if error is CancellationError { update(.idle); return }
        let message: String
        switch error as? Command.Failure {
        case .invalid: message = String(localized: "Check the dimensions, angle, color or quality.")
        case .unsupported: message = String(localized: "This image format is unavailable.")
        case .decoding: message = String(localized: "Couldn’t decode the image.")
        case .multiple: message = String(localized: "Animated and multipage images are unsupported.")
        case .subject: message = String(localized: "No foreground subject was found.")
        case .tool: message = String(localized: "Required image tool unavailable. Check cjxl for JPEG XL or SVGO for SVG optimization.")
        case .encoding: message = String(localized: "Couldn’t encode the image.")
        case nil: message = error.localizedDescription
        }
        update(.failed(message))
    }
}
