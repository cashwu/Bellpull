import Foundation
import Testing

@testable import Bellpull

/// Runs the bundled helper, since its exit status is what the indexer records.
extension ClipboardSuite.ClipboardTextTests {
    @Test(.timeLimit(.minutes(1)), arguments: ["empty.png", "empty.pdf"])
    func aZeroByteFileCompletesEmpty(name: String) async throws {
        let text = try await ClipboardTextWorker.extract(fileItem(name, containing: Data()))
        #expect(text.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["damaged.png", "damaged.pdf"])
    func aDamagedFileStillFails(name: String) async throws {
        let item = try fileItem(name, containing: Data("x".utf8))
        await #expect(throws: ClipboardTextWorker.Failure.recognition) {
            try await ClipboardTextWorker.extract(item)
        }
    }

    private func fileItem(_ name: String, containing data: Data) throws -> ClipboardItem {
        let url = scratch.url.appending(path: name)
        try data.write(to: url)
        return ClipboardItem(filePath: url.path, sourceBundleID: nil)
    }
}
