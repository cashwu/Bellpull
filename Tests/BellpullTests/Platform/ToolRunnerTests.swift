import Foundation
import Testing

@testable import Tinycast

extension PlatformSuite {
    @Suite("Tool runner")
    struct ToolRunnerTests {
        private let shell = URL(filePath: "/bin/sh")

        @Test func aSuccessfulToolReturnsWhatItPrinted() async throws {
            let result = try await ToolRunner.run(shell, ["-c", "echo first; echo second >&2"])
            #expect(result.succeeded)
            #expect(result.output == "first\nsecond\n")
        }

        @Test func aFailingToolKeepsItsStatusAndTheEndOfItsOutput() async throws {
            let result = try await ToolRunner.run(shell, ["-c", "seq 1 20; exit 3"])
            #expect(!result.succeeded)
            #expect(result.status == 3)
            #expect(result.tail == (13...20).map(String.init).joined(separator: "\n"))
        }

        @Test func aToolPastItsTimeoutIsStopped() async throws {
            let result = try await ToolRunner.run(URL(filePath: "/bin/sleep"), ["30"], timeout: 0.1)
            #expect(result.status == SIGTERM)
        }

        @Test func aMissingToolThrows() async {
            await #expect(throws: (any Error).self) {
                try await ToolRunner.run(URL(filePath: "/nonexistent/tool"), [])
            }
        }
    }
}
