import Foundation
import Testing

@testable import FileIndexing

@Suite struct FileSearchToolchainIgnoreTests {
    @Test(
        "E1–E3: toolchain, VM and T3 Code folders are skipped by default",
        arguments: [
            ("/Users/test/.cargo", true), ("/Users/test/.rustup", true), ("/Users/test/.orbstack", true),
            ("/Users/test/.gradle", true), ("/Users/test/Developer/app/.gradle", true),
            ("/Users/test/.t3", true), ("/Users/test/Developer/app/.t3", true),
            ("/Users/test/Developer/app/.cargo", false), ("/Users/test/Developer/app/build.gradle", false)
        ])
    func toolchainFoldersAreSkippedByDefault(_ path: String, _ expected: Bool) {
        let ignore = FileSearchIgnoreList(
            patterns: FileSearchIgnoreList.defaults, homeDirectory: URL(filePath: "/Users/test"))
        let name = URL(filePath: path).lastPathComponent
        let excluded = name.withCString { ignore.excludes(name: $0, length: name.utf8.count) { path } }
        #expect(excluded == expected)
    }

    @Test("E4: rules the user had already added are listed once, as defaults")
    func rulesAlreadyAddedByTheUserFoldIntoTheDefaults() {
        let added = ["~/.orbstack", "~/.cargo", "~/.rustup", ".gradle", ".t3", "~/Library/Preferences"]
        #expect(
            FileSearchIgnoreList.patterns(added: added, removedDefaults: [])
                == FileSearchIgnoreList.defaults + ["~/Library/Preferences"])
    }
}
