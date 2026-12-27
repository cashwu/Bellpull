import Foundation
import Synchronization
import Testing

@testable import Tinycast

/// Image files whose bytes are the text `ScriptedRecognizer` reads back out of them.
struct ScreenshotFolder {
    let url: URL

    init(_ url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// The design's folder `A`: `a3` is the newest.
    static func sample(at url: URL) throws -> ScreenshotFolder {
        let folder = try ScreenshotFolder(url)
        try folder.add("a1.png", text: "", minute: 1)
        try folder.add("a2.png", text: "發票號碼\nport 8080", minute: 2)
        try folder.add("a3.png", text: "Invoice 8080", minute: 3)
        return folder
    }

    @discardableResult
    func add(_ name: String, text: String, minute: Int) throws -> URL {
        let file = url.appending(path: name)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file, options: .atomic)
        let date = Date(timeIntervalSince1970: 1_700_000_000 + Double(minute) * 60)
        try FileManager.default.setAttributes(
            [.creationDate: date, .modificationDate: date], ofItemAtPath: file.path)
        return file
    }

    func remove(_ name: String) throws {
        try FileManager.default.removeItem(at: url.appending(path: name))
    }

    static func setPermissions(_ mode: Int, of url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }
}

/// Stands in for the helper, and records which images it was asked to read.
final class ScriptedRecognizer: Sendable {
    typealias Answer = @Sendable (_ url: URL, _ call: Int) async throws -> String

    private let names = Mutex<[String]>([])
    private let answer: Answer

    init(answer: @escaping Answer = { url, _ in try String(contentsOf: url, encoding: .utf8) }) {
        self.answer = answer
    }

    var calls: [String] { names.withLock { $0 } }

    func recognize(_ url: URL) async throws -> String {
        let name = url.lastPathComponent
        let call = names.withLock {
            $0.append(name)
            return $0.count { $0 == name }
        }
        return try await answer(url, call)
    }
}

/// Holds one recognition in flight until the test lets it finish.
final class RecognitionGate: Sendable {
    private let started = AsyncStream<Void>.makeStream()
    private let released = AsyncStream<Void>.makeStream()

    /// Ignores cancellation, as a helper that had already answered would.
    func pass() async {
        started.continuation.yield()
        let released = released.stream
        await Task.detached { for await _ in released { break } }.value
    }

    func waitUntilStarted() async {
        for await _ in started.stream { break }
    }

    func release() { released.continuation.yield() }
}

@MainActor
final class ScreenshotScenario {
    let library: ScreenshotLibrary
    let recognizer: ScriptedRecognizer
    let waits = ControlledWaits()
    let store: URL

    init(
        in scratch: ScratchDirectory, holdingWaits: Bool = false,
        recognizer: ScriptedRecognizer = ScriptedRecognizer(),
        isIdle: @escaping () -> Bool = { true },
        isCloudOnly: @escaping ScreenshotLibrary.IsCloudOnly = { _, _ in false }
    ) {
        store = scratch.url.appending(path: "Store", directoryHint: .isDirectory)
        self.recognizer = recognizer
        if !holdingWaits { waits.releaseAll() }
        library = ScreenshotLibrary(
            directory: store, recognize: { try await recognizer.recognize($0) }, isIdle: isIdle,
            wait: waits.suspend, isCloudOnly: isCloudOnly)
    }

    isolated deinit { library.stop() }

    var names: [String] { library.results?.images.map(\.url.lastPathComponent) ?? [] }

    func open(_ folders: [URL]) async {
        library.apply(folders: folders)
        await library.waitUntilSettled()
    }

    func refresh() async {
        library.refresh()
        await library.waitUntilSettled()
    }

    func search(_ query: String) async -> [String] {
        library.search(query)
        await library.waitUntilSettled()
        return names
    }

    /// For what only an outside event ends; the test carries the time limit.
    func waitForResults(_ matches: (ScreenshotResults) -> Bool) async {
        let library = library
        for await results in Observations({ library.results }) {
            if let results, matches(results) { return }
        }
    }

    /// Whether any stored file still holds the text.
    func storeContains(_ text: String) throws -> Bool {
        guard FileManager.default.fileExists(atPath: store.path) else { return false }
        return try FileManager.default.contentsOfDirectory(at: store, includingPropertiesForKeys: nil)
            .contains { try Data(contentsOf: $0).range(of: Data(text.utf8)) != nil }
    }
}
