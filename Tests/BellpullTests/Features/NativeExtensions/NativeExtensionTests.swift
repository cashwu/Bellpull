import Foundation
import Testing
@testable import Bellpull

@MainActor
struct NativeExtensionTests {
    @Test func approvalIsPerInstallE5() async throws {
        let scratch = try ScratchDirectory()
        let root = scratch.url.appending(path: "packages")
        let store = NativeExtensionStore(root: root) { _ in "demo" }
        let source = URL(filePath: "/usr/bin/true")
        try await store.install(source)
        let first = try #require(store.items.first)
        #expect(!first.approved)
        await #expect(throws: (any Error).self) { try await store.executable(for: first) }
        try store.setApproved(true, for: first)
        let approved = try #require(store.items.first)
        let url = try await store.executable(for: approved)
        #expect(url != source)
        #expect(FileManager.default.isExecutableFile(atPath: url.path))
        try await store.install(source)
        #expect(store.items.count == 1)
        #expect(store.items.first?.approved == false)
        await #expect(throws: (any Error).self) { try await store.executable(for: approved) }
    }

    @Test func rejectsForeignSignatureE6() {
        #expect(throws: (any Error).self) { try NativeSignature.verify(URL(filePath: "/usr/bin/true")) }
    }

    @Test func revocationAndCancellationE7() async throws {
        let scratch = try ScratchDirectory()
        let store = NativeExtensionStore(root: scratch.url) { _ in "demo" }
        let file = URL(filePath: "/usr/bin/true")
        try await store.install(file)
        try store.setApproved(true, for: #require(store.items.first))
        let item = try #require(store.items.first)
        let peer = NativeExtensionStore(root: scratch.url) { _ in "demo" }
        try peer.setApproved(false, for: item)
        await #expect(throws: (any Error).self) { try await store.executable(for: item) }
        store.reload()
        #expect(store.items.first?.approved == false)
        let update = Task { try await store.install(file) }
        update.cancel()
        await #expect(throws: CancellationError.self) { try await update.value }
        #expect(store.items == peer.items)
    }

    @Test func replacedBytesAndInvalidUpdateAreRejectedE6() async throws {
        let scratch = try ScratchDirectory()
        let store = NativeExtensionStore(root: scratch.url) { url in
            guard try Data(contentsOf: url).count > 1 else { throw CocoaError(.fileReadCorruptFile) }
            return "demo"
        }
        try await store.install(URL(filePath: "/usr/bin/true"))
        try store.setApproved(true, for: #require(store.items.first))
        let item = try #require(store.items.first)
        let invalid = scratch.url.appending(path: "invalid")
        try Data().write(to: invalid)
        await #expect(throws: (any Error).self) { try await store.install(invalid) }
        let url = try await store.executable(for: item)
        try Data([1, 2]).write(to: url, options: .atomic)
        await #expect(throws: (any Error).self) { try await store.executable(for: item) }
    }
}
