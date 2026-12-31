import Foundation
import Testing

@testable import Bellpull

extension PlatformSuite {
    /// Case numbers refer to the plan `2026-12-24-fish-executable-lookup.md`.
    @Suite("Executable Locator")
    struct ExecutableLocatorTests {
        @Test(
            arguments: [
                // E1: cursor-shape sequences, the first with no newline of its own.
                "\u{1b}[6 qbellpull-locator:/bin/ls\n\u{1b}[2 q",
                // E2: startup and logout text on lines of their own.
                "Welcome\nbellpull-locator:/bin/ls\nGoodbye\n",
                // R1: the last marked line wins.
                "bellpull-locator:/bin/cat\nbellpull-locator:/bin/ls\n"
            ])
        func theMarkedPathIsFoundAroundOtherOutput(_ output: String) async throws {
            #expect(try await Self.lookup(printing: output) == "/bin/ls")
        }

        @Test(
            arguments: [
                // E3: no marker, though a line on its own looks like a path.
                "\u{1b}[6 qWelcome\n/bin/ls\n\u{1b}[2 q",
                // E4: nothing after the marker.
                "\u{1b}[6 qbellpull-locator:\n\u{1b}[2 q",
                // R2: an alias or a builtin is not an absolute path.
                "bellpull-locator:ls\n"
            ])
        func outputWithoutAMarkedAbsolutePathFindsNothing(_ output: String) async throws {
            #expect(try await Self.lookup(printing: output) == nil)
        }

        @Test func theLookupCarriesTheMarkersAShellConfigChecks() async throws {
            let script = #"printf 'bellpull-locator:/%s/%s\n' "$BELLPULL" "$TINYCAST""#
            #expect(try await Self.lookup(running: script) == "/1/1")
        }

        /// Stands in for the reader's fish, whose own configuration must not decide the result.
        private static func lookup(printing output: String) async throws -> String? {
            let scratch = try ScratchDirectory("locator-output")
            defer { withExtendedLifetime(scratch) {} }
            let answer = scratch.url.appending(path: "output")
            try Data(output.utf8).write(to: answer)
            return try await lookup(running: "exec /bin/cat '\(answer.path)'")
        }

        private static func lookup(running script: String) async throws -> String? {
            let scratch = try ScratchDirectory("locator")
            defer { withExtendedLifetime(scratch) {} }
            let shell = scratch.url.appending(path: "fish")
            try Data("#!/bin/sh\n\(script)\n".utf8).write(to: shell)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell.path)
            return await ExecutableLocator.shellLookup("ls", shell: shell)
        }
    }
}
