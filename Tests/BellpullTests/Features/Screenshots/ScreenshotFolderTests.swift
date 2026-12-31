import Foundation
import Synchronization
import Testing

@testable import Bellpull

extension ScreenshotSuite {
    @Suite("Folders")
    @MainActor
    struct ScreenshotFolderTests {
        private let scratch: ScratchDirectory

        init() throws { scratch = try ScratchDirectory("screenshots") }

        private func folder(_ name: String) -> URL {
            scratch.url.appending(path: name, directoryHint: .isDirectory)
        }

        @Test("E1: images are listed newest first")
        func newestFirst() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(scenario.names == ["a3.png", "a2.png", "a1.png"])
            #expect(scenario.library.results?.query.isEmpty == true)
            #expect(scenario.library.results?.unreadableFolders == [])
        }

        @Test("R6: images made at the same time are ordered by path")
        func sameTimeOrdersByPath() async throws {
            let a = try ScreenshotFolder(folder("A"))
            for name in ["c.png", "a.png", "b.png"] { try a.add(name, text: name, minute: 1) }
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(scenario.names == ["a.png", "b.png", "c.png"])
        }

        @Test("R6: an image with no creation time goes by when it was modified")
        func missingCreationTime() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let file = try a.add("old.png", text: "", minute: 9)
            try FileManager.default.setAttributes(
                [.creationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: file.path)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(scenario.names == ["old.png", "a3.png", "a2.png", "a1.png"])
        }

        @Test("An image dated centuries ago is listed like any other")
        func ancientModificationTime() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let zeroFileTime = timeval(tv_sec: -11_644_473_600, tv_usec: 0)
            try #require(utimes(a.url.appending(path: "a1.png").path, [zeroFileTime, zeroFileTime]) == 0)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(scenario.names.count == 3)
        }

        @Test("E6: an image under two chosen folders appears once", arguments: [true, false])
        func overlappingFolders(parentFirst: Bool) async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open(parentFirst ? [scratch.url, a.url] : [a.url, scratch.url])
            #expect(scenario.names == ["a3.png", "a2.png", "a1.png"])
        }

        @Test("E7: only images, and nothing hidden, packaged or linked")
        func onlyImages() async throws {
            let a = try ScreenshotFolder(folder("A"))
            for name in [
                "movie.mp4", "paper.pdf", ".hidden.png", "X.photoslibrary/in.png", ".secret/in.png",
                "sub/b.jpg"
            ] {
                try a.add(name, text: name, minute: 1)
            }
            let outside = try ScreenshotFolder(folder("Outside")).add("out.png", text: "", minute: 2)
            for (name, target) in [("link.png", outside), ("linked", folder("Outside"))] {
                try FileManager.default.createSymbolicLink(
                    at: a.url.appending(path: name), withDestinationURL: target)
            }
            var flagged = try a.add("Flagged/in.png", text: "", minute: 3).deletingLastPathComponent()
            var values = URLResourceValues()
            values.isHidden = true
            try flagged.setResourceValues(values)

            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(scenario.names == ["b.jpg"])
        }

        @Test("R2: a chosen folder that is a symlink lists what it points to")
        func chosenSymlink() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let link = folder("Link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: a.url)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([link, a.url])
            #expect(scenario.names == ["a3.png", "a2.png", "a1.png"])
        }

        @Test("E8: a missing folder is reported, spares the others, and keeps its text")
        func missingFolder() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let b = try ScreenshotFolder(folder("B"))
            try b.add("b.png", text: "other", minute: 9)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url, b.url])
            let recognized = scenario.recognizer.calls.count

            try FileManager.default.moveItem(at: a.url, to: folder("Away"))
            await scenario.refresh()
            #expect(scenario.names == ["b.png"])
            #expect(scenario.library.results?.unreadableFolders == [a.url])

            try FileManager.default.moveItem(at: folder("Away"), to: a.url)
            await scenario.refresh()
            #expect(scenario.library.results?.unreadableFolders == [])
            #expect(await scenario.search("invoice") == ["a3.png"])
            #expect(scenario.recognizer.calls.count == recognized)
        }

        @Test("R4: a missing chosen folder keeps its text even when its parent is chosen too")
        func missingNestedFolder() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            try a.add("sub/s.png", text: "Nested", minute: 4)
            let sub = a.url.appending(path: "sub", directoryHint: .isDirectory)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url, sub])
            try FileManager.default.moveItem(at: sub, to: folder("Away"))
            await scenario.refresh()
            #expect(scenario.names == ["a3.png", "a2.png", "a1.png"])
            #expect(try scenario.storeContains("nested"))
        }

        @Test("R4: text survives a chosen symlink that cannot be resolved for a while")
        func unresolvableSymlinkKeepsText() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let link = folder("Link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: a.url)
            let first = ScreenshotScenario(in: scratch)
            await first.open([link])
            #expect(first.recognizer.calls.count == 3)
            first.library.stop()

            try FileManager.default.removeItem(at: link)
            let second = ScreenshotScenario(in: scratch)
            await second.open([link])
            #expect(second.library.results?.unreadableFolders == [link])
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: a.url)
            await second.refresh()
            #expect(await second.search("invoice") == ["a3.png"])
            #expect(second.recognizer.calls == [])
        }

        @Test("E27: a folder without permission is reported", arguments: [0o000, 0o600])
        func deniedFolder(mode: Int) async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            try ScreenshotFolder.setPermissions(mode, of: a.url)
            defer { try? ScreenshotFolder.setPermissions(0o700, of: a.url) }
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(scenario.names == [])
            #expect(scenario.library.results?.unreadableFolders == [a.url])
        }

        @Test("E22: cloud-only images and folders are neither listed nor read, and keep their text")
        func cloudOnly() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            try a.add("sub/s.png", text: "nested", minute: 4)
            try a.add("never.png", text: "never", minute: 5)
            let cloud = Mutex<Set<String>>(["never.png"])
            let scenario = ScreenshotScenario(
                in: scratch,
                isCloudOnly: { path, _ in
                    cloud.withLock { $0.contains((path as NSString).lastPathComponent) }
                })
            await scenario.open([a.url])
            #expect(scenario.names == ["s.png", "a3.png", "a2.png", "a1.png"])

            cloud.withLock { $0 = ["never.png", "a3.png", "sub"] }
            await scenario.refresh()
            #expect(scenario.names == ["a2.png", "a1.png"])
            #expect(scenario.library.results?.unreadableFolders == [])

            cloud.withLock { $0 = ["never.png"] }
            await scenario.refresh()
            #expect(await scenario.search("invoice") == ["a3.png"])
            #expect(await scenario.search("nested") == ["s.png"])
            #expect(scenario.recognizer.calls.sorted() == ["a1.png", "a2.png", "a3.png", "s.png"])
        }

        @Test("R3: an image that turned cloud-only while it queued is not read")
        func cloudOnlyWhileQueued() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let isCloud = Mutex(false)
            let scenario = ScreenshotScenario(
                in: scratch, holdingWaits: true,
                isCloudOnly: { path, _ in path.hasSuffix("a3.png") && isCloud.withLock { $0 } })
            scenario.library.apply(folders: [a.url])
            await scenario.waitForResults { $0.images.count == 3 }
            isCloud.withLock { $0 = true }
            scenario.waits.releaseAll()
            await scenario.library.waitUntilSettled()
            #expect(scenario.recognizer.calls == ["a2.png", "a1.png"])
            #expect(scenario.names == ["a2.png", "a1.png"])
        }

        @Test("R5: a file added, rewritten, renamed or deleted is noticed")
        func watching() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])

            try a.add("sub/new.png", text: "fresh", minute: 9)
            await scenario.waitForResults { $0.images.first?.url.lastPathComponent == "new.png" }

            try a.add("a3.png", text: "rewritten", minute: 10)
            await scenario.waitForResults { $0.images.first?.url.lastPathComponent == "a3.png" }

            try FileManager.default.moveItem(
                at: a.url.appending(path: "a3.png"), to: a.url.appending(path: "a4.png"))
            await scenario.waitForResults { $0.images.first?.url.lastPathComponent == "a4.png" }

            try a.remove("a4.png")
            await scenario.waitForResults { $0.images.count == 3 }
            #expect(scenario.names == ["new.png", "a2.png", "a1.png"])
        }

        @Test("R5: a chosen folder that comes back is noticed")
        func watchingAMissingFolder() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            try FileManager.default.moveItem(at: a.url, to: folder("Away"))
            await scenario.waitForResults { $0.unreadableFolders == [a.url] }
            try FileManager.default.moveItem(at: folder("Away"), to: a.url)
            await scenario.waitForResults { $0.images.count == 3 }
        }

        @Test(
            "Changes inside a skipped folder start no read",
            arguments: [
                ("A/X.photoslibrary/db", true), ("A/.secret", true), ("A", false), ("A/sub", false),
                ("A/brand-new", false), ("A/X.photoslibrary2", false),
                ("A/.chosen/other", true), ("A/.chosen/deep/shots", false),
                ("A/.chosen/deep/shots/new", false)
            ])
        func ignoredChanges(_ path: String, _ isIgnored: Bool) async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            for name in ["X.photoslibrary/in.png", ".secret/in.png", "sub/b.jpg"] {
                try a.add(name, text: "", minute: 1)
            }
            let root = try #require(ScreenshotScanner.resolve(scratch.url.path))
            let chosen = a.url.appending(path: ".chosen/deep/shots", directoryHint: .isDirectory)
            _ = try ScreenshotFolder(chosen)
            let scan = try await ScreenshotScanner(isCloudOnly: { _, _ in false })
                .scan([a.url.path, chosen.path])
            #expect(scan.ignoresChanges(in: root + "/" + path) == isIgnored)
        }

        @Test("R5: a chosen folder below a skipped one is noticed when it comes back")
        func watchingAMissingFolderBelowASkippedOne() async throws {
            // By its real path: an event for any other spelling never looks skipped.
            let root = URL(filePath: try #require(ScreenshotScanner.resolve(scratch.url.path)))
            let a = try ScreenshotFolder.sample(at: root.appending(path: "A"))
            let shots = root.appending(path: "A/.hidden/shots")
            try a.add(".hidden/shots/s.png", text: "", minute: 9)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url, shots])
            #expect(scenario.names.first == "s.png")
            try FileManager.default.moveItem(at: shots, to: root.appending(path: "Away"))
            await scenario.waitForResults { $0.unreadableFolders == [shots] }
            await scenario.library.waitUntilSettled()
            try FileManager.default.moveItem(at: root.appending(path: "Away"), to: shots)
            await scenario.waitForResults { $0.images.count == 4 }
        }

        @Test("Nothing is reported before the first read finishes, or while off")
        func nilUntilRead() async throws {
            let a = try ScreenshotFolder.sample(at: folder("A"))
            let scenario = ScreenshotScenario(in: scratch)
            #expect(scenario.library.results == nil)
            scenario.library.apply(folders: [a.url])
            scenario.library.search("invoice")
            #expect(scenario.library.results == nil)
            await scenario.library.waitUntilSettled()
            #expect(scenario.names == ["a3.png"])
            scenario.library.apply(folders: nil)
            #expect(scenario.library.results == nil)
            await scenario.refresh()
            #expect(scenario.library.results == nil)
        }
    }
}
