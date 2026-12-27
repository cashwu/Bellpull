import AppKit
import Foundation
import Synchronization
import Testing

@testable import Tinycast

extension ScreenshotSuite {
    @Suite("Recognition")
    @MainActor
    struct ScreenshotRecognitionTests {
        private struct Failure: Error {}

        private let scratch: ScratchDirectory
        private let a: ScreenshotFolder

        init() throws {
            scratch = try ScratchDirectory("screenshots")
            a = try .sample(at: scratch.url.appending(path: "A", directoryHint: .isDirectory))
        }

        @Test("R17: newest first, one at a time, with a pause before each")
        func order() async throws {
            let scenario = ScreenshotScenario(in: scratch, holdingWaits: true)
            scenario.library.apply(folders: [a.url])
            for expected in [["a3.png"], ["a3.png", "a2.png"], ["a3.png", "a2.png", "a1.png"]] {
                let wait = try await scenario.waits.next()
                #expect(wait.duration == .milliseconds(250))
                #expect(scenario.recognizer.calls == Array(expected.dropLast()))
                wait.release()
                await scenario.waitForResults { $0.pendingCount == 3 - expected.count }
                #expect(scenario.recognizer.calls == expected)
            }
        }

        @Test("R17: nothing is read while the Mac is in use")
        func busy() async throws {
            var isIdle = false
            let scenario = ScreenshotScenario(in: scratch, holdingWaits: true, isIdle: { isIdle })
            scenario.library.apply(folders: [a.url])
            try await scenario.waits.next().release()
            let pause = try await scenario.waits.next()
            #expect(pause.duration == .seconds(2))
            #expect(scenario.recognizer.calls == [])
            isIdle = true
            pause.release()
            scenario.waits.releaseAll()
            await scenario.library.waitUntilSettled()
            #expect(scenario.recognizer.calls == ["a3.png", "a2.png", "a1.png"])
        }

        @Test("R17: an image that arrives during recognition is read next")
        func newImageJumpsTheQueue() async throws {
            let gate = RecognitionGate()
            let recognizer = ScriptedRecognizer { url, _ in
                if url.lastPathComponent == "a3.png" { await gate.pass() }
                return ""
            }
            let scenario = ScreenshotScenario(in: scratch, recognizer: recognizer)
            scenario.library.apply(folders: [a.url])
            await gate.waitUntilStarted()
            try a.add("a4.png", text: "", minute: 4)
            scenario.library.refresh()
            await scenario.waitForResults { $0.images.count == 4 }
            gate.release()
            await scenario.library.waitUntilSettled()
            #expect(recognizer.calls == ["a3.png", "a4.png", "a2.png", "a1.png"])
        }

        @Test("E11: text outlives a relaunch")
        func relaunch() async throws {
            let first = ScreenshotScenario(in: scratch)
            await first.open([a.url])
            first.library.stop()
            let second = ScreenshotScenario(in: scratch)
            await second.open([a.url])
            #expect(await second.search("invoice") == ["a3.png"])
            #expect(second.library.results?.pendingCount == 0)
            #expect(second.recognizer.calls == [])
        }

        @Test("E12: a replaced image loses its old text and is read again")
        func replaced() async throws {
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            let old = try #require(scenario.library.results?.images.first)
            try a.add("a3.png", text: "Receipt", minute: 8)
            await scenario.refresh()
            #expect(scenario.library.results?.images.first?.id == old.id)
            #expect(scenario.library.results?.images.first != old)
            #expect(await scenario.search("invoice") == [])
            #expect(await scenario.search("receipt") == ["a3.png"])
        }

        @Test("R18: the old text stops matching before the new text arrives")
        func replacedButUnread() async throws {
            let scenario = ScreenshotScenario(in: scratch, holdingWaits: true)
            scenario.library.apply(folders: [a.url])
            scenario.library.search("invoice")
            try await scenario.waits.next().release()
            await scenario.waitForResults { $0.pendingCount == 2 }
            #expect(scenario.names == ["a3.png"])
            try a.add("a3.png", text: "Receipt", minute: 8)
            scenario.library.refresh()
            await scenario.waitForResults { $0.pendingCount == 3 }
            #expect(scenario.names == [])
        }

        @Test("E13: an image rewritten while it is read is read again")
        func rewrittenDuringRecognition() async throws {
            let folder = a
            let recognizer = ScriptedRecognizer { url, call in
                if url.lastPathComponent == "a3.png", call == 1 {
                    try folder.add("a3.png", text: "Receipt", minute: 8)
                    return "Stale"
                }
                return try String(contentsOf: url, encoding: .utf8)
            }
            let scenario = ScreenshotScenario(in: scratch, recognizer: recognizer)
            await scenario.open([a.url])
            #expect(await scenario.search("stale") == [])
            #expect(await scenario.search("receipt") == ["a3.png"])
            #expect(recognizer.calls.count { $0 == "a3.png" } == 2)
        }

        @Test("E14: a failing image is tried three times, 30 seconds apart, then left alone")
        func failures() async throws {
            let recognizer = ScriptedRecognizer { url, _ in
                guard url.lastPathComponent != "a3.png" else { throw Failure() }
                return try String(contentsOf: url, encoding: .utf8)
            }
            let scenario = ScreenshotScenario(in: scratch, holdingWaits: true, recognizer: recognizer)
            scenario.library.apply(folders: [a.url])
            var retries = 0
            while retries < 2 {
                let wait = try await scenario.waits.next()
                if wait.duration == .seconds(30) {
                    retries += 1
                    #expect(recognizer.calls.count { $0 == "a3.png" } == retries)
                } else {
                    #expect(wait.duration == .milliseconds(250))
                }
                wait.release()
            }
            scenario.waits.releaseAll()
            await scenario.library.waitUntilSettled()
            await scenario.refresh()
            #expect(recognizer.calls.count { $0 == "a3.png" } == 3)
            #expect(scenario.library.results?.pendingCount == 0)
            #expect(await scenario.search("發票") == ["a2.png"])
            #expect(await scenario.search("a3") == ["a3.png"])
        }

        @Test("R19: a retry can succeed")
        func retrySucceeds() async throws {
            let recognizer = ScriptedRecognizer { url, call in
                if call < 3 { throw Failure() }
                return try String(contentsOf: url, encoding: .utf8)
            }
            let scenario = ScreenshotScenario(in: scratch, recognizer: recognizer)
            await scenario.open([a.url])
            #expect(await scenario.search("invoice") == ["a3.png"])
            #expect(recognizer.calls.count == 9)
        }

        @Test("R18, R19: an image rewritten after a failure does not wait out the retry")
        func rewrittenAfterFailure() async throws {
            let recognizer = ScriptedRecognizer { url, call in
                if url.lastPathComponent == "a3.png", call == 1 { throw Failure() }
                return try String(contentsOf: url, encoding: .utf8)
            }
            let scenario = ScreenshotScenario(in: scratch, holdingWaits: true, recognizer: recognizer)
            scenario.library.apply(folders: [a.url])
            try await scenario.waits.next().release()
            // The retry and the pause before `a2`, in either order.
            let waits = [try await scenario.waits.next(), try await scenario.waits.next()]
            let retry = try #require(waits.first { $0.duration == .seconds(30) })
            try a.add("a3.png", text: "Receipt", minute: 8)
            scenario.library.refresh()
            scenario.library.search("receipt")
            waits.first { $0.duration != .seconds(30) }?.release()
            for _ in 0..<2 { try await scenario.waits.next().release() }
            await scenario.waitForResults { $0.pendingCount == 0 }
            #expect(scenario.names == ["a3.png"])
            retry.release()
        }

        @Test("R19: a retry from before its folder was removed does not hasten the next one")
        func outdatedRetry() async throws {
            let folder = try ScreenshotFolder(scratch.url.appending(path: "Failing"))
            try folder.add("f.png", text: "", minute: 1)
            let scenario = ScreenshotScenario(
                in: scratch, holdingWaits: true, recognizer: ScriptedRecognizer { _, _ in throw Failure() })
            /// Starts the image that is due, and returns the retry its failure asks for.
            func failOnce() async throws -> ControlledWaits.Wait {
                try await scenario.waits.next().release()
                while true {
                    let wait = try await scenario.waits.next()
                    if wait.duration == .seconds(30) { return wait }
                    wait.release()
                }
            }
            scenario.library.apply(folders: [folder.url])
            let outdated = try await failOnce()
            scenario.library.apply(folders: [])
            await scenario.waitForResults { $0.images.isEmpty }
            scenario.library.apply(folders: [folder.url])
            let current = try await failOnce()
            outdated.release()
            // The pause before whatever the outdated retry thinks is due.
            try await scenario.waits.next().release()
            // An exclusion window: it would read the image in it.
            try await Task.sleep(for: .milliseconds(200))
            #expect(scenario.recognizer.calls.count == 2)
            current.release()
            scenario.waits.releaseAll()
            await scenario.library.waitUntilSettled()
            #expect(scenario.recognizer.calls.count == 4)
        }

        @Test("R19: a failure noted just as the folders change is still retried")
        func foldersChangeWhileAFailureIsNoted() async throws {
            let folder = try ScreenshotFolder(scratch.url.appending(path: "Failing"))
            try folder.add("f.png", text: "Found", minute: 1)
            let holdsNextLook = Mutex(false)
            let looking = AsyncStream<Void>.makeStream()
            let gate = Pipe()
            let scenario = ScreenshotScenario(
                in: scratch,
                recognizer: ScriptedRecognizer { url, call in
                    guard url.lastPathComponent == "f.png", call == 1 else {
                        return try String(contentsOf: url, encoding: .utf8)
                    }
                    holdsNextLook.withLock { $0 = true }
                    throw Failure()
                },
                isCloudOnly: { _, _ in
                    let isHeld = holdsNextLook.withLock { held in
                        defer { held = false }
                        return held
                    }
                    if isHeld {
                        looking.continuation.yield()
                        _ = try? gate.fileHandleForReading.read(upToCount: 1)
                    }
                    return false
                })
            scenario.library.apply(folders: [folder.url])
            for await _ in looking.stream { break }
            scenario.library.apply(folders: [folder.url, a.url])
            try gate.fileHandleForWriting.write(contentsOf: Data([0]))
            await scenario.library.waitUntilSettled()
            #expect(scenario.recognizer.calls.count { $0 == "f.png" } == 2)
            #expect(scenario.library.results?.pendingCount == 0)
        }

        @Test("E18: turning the library off deletes the text")
        func off() async throws {
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            #expect(try scenario.storeContains("invoice"))
            scenario.library.apply(folders: nil)
            await scenario.library.waitUntilSettled()
            #expect(!FileManager.default.fileExists(atPath: scenario.store.path))
            await scenario.open([a.url])
            #expect(scenario.recognizer.calls.count == 6)
        }

        @Test("R21: text left by an earlier run is deleted when the library starts off")
        func offAtLaunch() async throws {
            let first = ScreenshotScenario(in: scratch)
            await first.open([a.url])
            #expect(try first.storeContains("invoice"))
            first.library.stop()
            let second = ScreenshotScenario(in: scratch)
            second.library.apply(folders: nil)
            await second.library.waitUntilSettled()
            #expect(!FileManager.default.fileExists(atPath: second.store.path))
        }

        @Test("E19: removing a folder deletes its text and no other")
        func removedFolder() async throws {
            let b = try ScreenshotFolder(scratch.url.appending(path: "AB", directoryHint: .isDirectory))
            try b.add("b.png", text: "Keepsake", minute: 1)
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url, b.url])
            await scenario.open([b.url])
            #expect(scenario.names == ["b.png"])
            #expect(try !scenario.storeContains("invoice"))
            #expect(await scenario.search("keepsake") == ["b.png"])
            #expect(scenario.recognizer.calls.count == 4)
        }

        @Test(
            "E25: text begun before the library was turned off, or lost the folder, is dropped",
            arguments: [true, false])
        func restoredDuringRecognition(turnsOff: Bool) async throws {
            let gate = RecognitionGate()
            let recognizer = ScriptedRecognizer { url, call in
                if url.lastPathComponent == "a3.png", call == 1 {
                    await gate.pass()
                    return "Stale"
                }
                return try String(contentsOf: url, encoding: .utf8)
            }
            let scenario = ScreenshotScenario(in: scratch, recognizer: recognizer)
            scenario.library.apply(folders: [a.url])
            await gate.waitUntilStarted()
            scenario.library.apply(folders: turnsOff ? nil : [])
            scenario.library.apply(folders: [a.url])
            // Listed again, so only its age keeps the old text out.
            await scenario.waitForResults { $0.images.count == 3 }
            // An exclusion window: a second recognition would start in it.
            try await Task.sleep(for: .milliseconds(200))
            #expect(recognizer.calls == ["a3.png"])
            gate.release()
            await scenario.library.waitUntilSettled()
            #expect(try !scenario.storeContains("stale"))
            #expect(await scenario.search("invoice") == ["a3.png"])
            #expect(recognizer.calls.count { $0 == "a3.png" } == 2)
        }

        @Test("E29: an unreadable subfolder keeps its text; a deleted or renamed one loses it")
        func subfolders() async throws {
            try a.add("locked/l.png", text: "Locked", minute: 5)
            try a.add("deleted/deep/d.png", text: "Deleted", minute: 6)
            try a.add("renamed/r.png", text: "Renamed", minute: 7)
            let locked = a.url.appending(path: "locked")
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])

            try ScreenshotFolder.setPermissions(0o000, of: locked)
            defer { try? ScreenshotFolder.setPermissions(0o700, of: locked) }
            try a.remove("deleted")
            try FileManager.default.moveItem(
                at: a.url.appending(path: "renamed"), to: scratch.url.appending(path: "Elsewhere"))
            try a.remove("a1.png")
            await scenario.refresh()
            #expect(scenario.names == ["a3.png", "a2.png"])
            #expect(scenario.library.results?.unreadableFolders == [])
            #expect(try scenario.storeContains("locked"))
            #expect(try !scenario.storeContains("deleted"))
            #expect(try !scenario.storeContains("renamed"))

            try ScreenshotFolder.setPermissions(0o700, of: locked)
            await scenario.refresh()
            #expect(await scenario.search("locked") == ["l.png"])
            #expect(scenario.recognizer.calls.count { $0 == "l.png" } == 1)
        }

        @Test("A damaged store is rebuilt")
        func damagedStore() async throws {
            let first = ScreenshotScenario(in: scratch)
            await first.open([a.url])
            first.library.stop()
            for file in try FileManager.default.contentsOfDirectory(
                at: first.store, includingPropertiesForKeys: nil)
            {
                try Data("not a database".utf8).write(to: file)
            }
            let second = ScreenshotScenario(in: scratch)
            await second.open([a.url])
            #expect(second.recognizer.calls.count == 3)
            #expect(await second.search("invoice") == ["a3.png"])
            second.library.stop()
            let third = ScreenshotScenario(in: scratch)
            await third.open([a.url])
            #expect(third.recognizer.calls == [])
        }

        @Test("R24: the store is left out of Time Machine")
        func excludedFromBackup() async throws {
            let scenario = ScreenshotScenario(in: scratch)
            await scenario.open([a.url])
            let values = try scenario.store.resourceValues(forKeys: [.isExcludedFromBackupKey])
            #expect(values.isExcludedFromBackup == true)
        }

        @Test("R17: the bundled helper reads a real image")
        func bundledHelper() async throws {
            let folder = try ScreenshotFolder(scratch.url.appending(path: "Real"))
            try Self.png(saying: "Invoice 8080").write(to: folder.url.appending(path: "shot.png"))
            let library = ScreenshotLibrary(
                directory: scratch.url.appending(path: "RealStore"), isIdle: { true })
            defer { library.stop() }
            library.apply(folders: [folder.url])
            await library.waitUntilSettled()
            library.search("invoice 8080")
            await library.waitUntilSettled()
            #expect(library.results?.images.map(\.url.lastPathComponent) == ["shot.png"])
            #expect(library.results?.pendingCount == 0)
        }

        private static func png(saying text: String) throws -> Data {
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 200, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSColor.white.setFill()
            NSRect(x: 0, y: 0, width: 800, height: 200).fill()
            (text as NSString).draw(
                at: NSPoint(x: 40, y: 70),
                withAttributes: [.font: NSFont.systemFont(ofSize: 48), .foregroundColor: NSColor.black])
            return try #require(bitmap.representation(using: .png, properties: [:]))
        }
    }
}
