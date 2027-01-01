#if DEBUG
import Foundation
import ProcessIO
import Testing

@testable import Bellpull

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct HelloSessionTests {
    @Test func explicitPathAndQueryAreRequiredE4() {
        let path = "/tmp/Hello World"
        #expect(HelloSession.executable(path: path, query: "hello world")?.path == path)
        #expect(HelloSession.executable(path: nil, query: "hello world") == nil)
        #expect(HelloSession.executable(path: "./hello", query: "hello world") == nil)
        #expect(HelloSession.executable(path: path, query: "hello") == nil)
    }

    @Test func failedChildLeavesSessionReusableE3() async throws {
        let session = HelloSession()
        defer { session.stop() }
        session.activate(URL(filePath: "/usr/bin/false"), locale: "en", dark: false)
        try await until { session.failed }
        #expect(session.pid == nil)
        session.activate(URL(filePath: "/bin/cat"), locale: "en", dark: false)
        #expect(session.pid != nil)
        try await until { session.failed }
    }

    @Test func lateFramesCannotReplaceANewerGreetingE2() async throws {
        let scratch = try ScratchDirectory()
        defer { withExtendedLifetime(scratch) {} }
        func child(_ name: String, frames: [(Int, String)]) throws -> URL {
            let file = scratch.url.appending(path: name)
            var script = "#!/bin/sh\n"
            for (revision, title) in frames {
                let json = #"{"type":"render","revision":\#(revision),"ui":{"type":"detail","isLoading":false,"markdown":"\#(title)","actions":[{"id":"greet","title":"Greet"}]}}"#
                let length = String(json.utf8.count, radix: 8)
                script += "printf '\\\(length)\\000\\000\\000%s' '\(json)'\n"
            }
            try Data((script + "exec /bin/sleep 30\n").utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            return file
        }
        let first = try child("old", frames: [(10, "previous")])
        let second = try child("new", frames: [(2, "current"), (1, "stale")])
        let session = HelloSession()
        defer { session.stop() }
        session.activate(first, locale: "en", dark: false)
        let previous = try #require(session.pid)
        session.stop()
        session.activate(second, locale: "en", dark: false)
        try await until { kill(previous, 0) == -1 && errno == ESRCH }
        #expect(session.text == "current")
    }

    @Test func pendingActionIsSentOnceWithDisplayedRevisionR3() async throws {
        struct Frame: Decodable {
            let type: String
            let revision: Int?
        }
        let scratch = try ScratchDirectory()
        defer { withExtendedLifetime(scratch) {} }
        let url = scratch.url.appending(path: "hello")
        let json = #"{"type":"render","revision":7,"ui":{"type":"detail","isLoading":false,"markdown":"ready","actions":[{"id":"greet","title":"Greet"}]}}"#
        let script = """
            #!/bin/sh
            printf '\\\(String(json.utf8.count, radix: 8))\\000\\000\\000%s' '\(json)'
            exec /bin/cat 3>&1 > "$0.frames"
            """
        try Data(script.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        let session = HelloSession()
        defer { session.stop() }
        session.activate(url, locale: "en", dark: false)
        let pid = try #require(session.pid)
        try await until { session.text == "ready" }
        session.activate(url, locale: "en", dark: false)
        session.activate(url, locale: "en", dark: false)
        session.stop()
        try await until { kill(pid, 0) == -1 && errno == ESRCH }
        let file = try FileHandle(forReadingFrom: url.appendingPathExtension("frames"))
        defer { try? file.close() }
        var frames: [Frame] = []
        while let frame = try PipeFraming.read(Frame.self, from: file, maximum: 8 << 20) {
            frames.append(frame)
        }
        #expect(frames.map(\.type) == ["start", "event", "stop"])
        #expect(frames.compactMap(\.revision) == [7])
    }

    @Test func oversizedHeaderFailsWithoutWaitingForPayloadR3() async throws {
        let scratch = try ScratchDirectory()
        defer { withExtendedLifetime(scratch) {} }
        // Little-endian 8 MiB + 1. Keep stdout open so EOF cannot cause the failure.
        let url = try script(in: scratch, "printf '\\001\\000\\200\\000'\nexec /bin/sleep 30")
        let session = HelloSession()
        defer { session.stop() }
        session.activate(url, locale: "en", dark: false)
        try await until { session.failed }
        #expect(session.pid == nil)
    }

    @Test func childDoesNotInheritHostEnvironmentR1() async throws {
        try #require(ProcessInfo.processInfo.environment["HOME"] != nil)
        let scratch = try ScratchDirectory()
        defer { withExtendedLifetime(scratch) {} }
        let url = try script(in: scratch, #"if [ "${HOME+x}" = x ]; then echo inherited; else echo isolated; fi > "$0.result""#)
        let session = HelloSession()
        defer { session.stop() }
        session.activate(url, locale: "en", dark: false)
        try await until { session.failed }
        let result = try String(contentsOf: url.appendingPathExtension("result"), encoding: .utf8)
        #expect(result == "isolated\n")
    }

    @Test func quitTerminatesActiveAndStoppingChildrenR4() async throws {
        let scratch = try ScratchDirectory()
        defer { withExtendedLifetime(scratch) {} }
        let url = try script(in: scratch, "exec /bin/sleep 30")
        let session = HelloSession(grace: .seconds(30))
        var children: [pid_t] = []
        defer { session.stop() }
        for _ in 0..<2 {
            session.activate(url, locale: "en", dark: false)
            children.append(try #require(session.pid))
            session.stop()
        }
        session.activate(url, locale: "en", dark: false)
        children.append(try #require(session.pid))
        session.prepareForTermination()
        #expect(session.pid == nil)
        try await until { children.allSatisfy { kill($0, 0) == -1 && errno == ESRCH } }
    }

    private func script(in scratch: ScratchDirectory, _ body: String) throws -> URL {
        let url = scratch.url.appending(path: "hello")
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url
    }

    enum Exit: CaseIterable { case edit, mode, hide }

    @Test(arguments: Exit.allCases)
    func closingStopsChildEvenIfItIgnoresStopE2(_ exit: Exit) async throws {
        let scratch = try ScratchDirectory()
        defer { withExtendedLifetime(scratch) {} }
        let url = try script(in: scratch, "exec /bin/sleep 30")
        let palette = PaletteState()
        palette.noteVisible(true)
        palette.query = "hello world"
        let session = palette.hello
        defer { session.stop() }
        session.activate(url, locale: "en", dark: false)
        let pid = try #require(session.pid)
        switch exit {
        case .edit: palette.query = ""
        case .mode: palette.mode = .clipboard
        case .hide: palette.noteVisible(false)
        }
        try await until { kill(pid, 0) == -1 && errno == ESRCH }
        #expect(session.text == nil)
        #expect(!session.failed)
    }

    private func until(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(4)
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }
}
#endif
