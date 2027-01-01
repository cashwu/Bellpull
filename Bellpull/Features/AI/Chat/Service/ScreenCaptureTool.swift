import Foundation

/// Lets the reader pick a region or a window in macOS's own selection. A closure, so a suite can pick.
struct ScreenCaptureTool: Sendable {
    enum Outcome: Equatable, Sendable {
        case picture(Data)
        case cancelled
        case failed
    }

    var capture: @Sendable () async -> Outcome

    static let live = Self { await run(URL(filePath: "/usr/sbin/screencapture")) }

    @concurrent
    static func run(_ tool: URL, in folder: URL = FileManager.default.temporaryDirectory) async -> Outcome {
        let file = folder.appending(path: "\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        // Interactive, without the window's shadow or the shutter sound; the reader may take any time.
        guard let result = try? await ToolRunner.run(tool, ["-i", "-o", "-x", file.path], timeout: nil)
        else { return .failed }
        if let picture = try? Data(contentsOf: file), !picture.isEmpty { return .picture(picture) }
        // Escape leaves no file and no word; a real failure says something.
        return result.output.allSatisfy(\.isWhitespace) ? .cancelled : .failed
    }
}
