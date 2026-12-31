import Foundation
import Testing

@testable import Tinycast

extension SnippetsTests {
    /// E1 and E6: a pinned snippet keeps its place by name.
    @Test(arguments: ["", "  ", ".md"])
    func libraryListsEverySnippetByName(_ query: String) async throws {
        let library = try await SnippetLibrary()
        let names = library.names(matching: query)

        #expect(names.count == 4)
        // Where the Chinese name sorts depends on the system language.
        #expect(names.filter { $0 != "你的建議是" } == ["~toch", "addr", "AWS login"])
        #expect(names.contains("你的建議是"))
    }

    @Test(arguments: [
        ("aws login", "AWS login"),  // E2: name
        ("~SUG", "你的建議是"),  // E3: keyword
        ("toch-2", "~toch"),  // E4: file name
        (" aws ", "AWS login"),  // E5: surrounding spaces, disabled snippet
    ])
    func libraryMatchesNameKeywordOrFileName(_ query: String, _ expected: String) async throws {
        #expect(try await SnippetLibrary().names(matching: query) == [expected])
    }

    @Test(arguments: [
        "bodyonly",  // E7
        "power aws",  // E8
        "Snippets",  // the folder, not the file name
    ])
    func libraryIgnoresBodiesAndKeepsTheQueryWhole(_ query: String) async throws {
        #expect(try await SnippetLibrary().names(matching: query).isEmpty)
    }

    /// E9
    @Test func libraryFollowsAnEditedKeyword() async throws {
        let library = try await SnippetLibrary()
        #expect(library.names(matching: "~sug") == ["你的建議是"])

        var record = try #require(library.store.snippets.first { $0.snippet.keyword == "~sug" })
        record.snippet.keyword = "~tip"
        _ = try await library.store.save(record)

        #expect(library.names(matching: "~sug").isEmpty)
        #expect(library.names(matching: "~tip") == ["你的建議是"])
    }

    /// The four snippets of the acceptance examples, loaded from files.
    @MainActor
    private final class SnippetLibrary {
        private let scratch: ScratchDirectory
        let store: SnippetsStore

        init() async throws {
            scratch = try ScratchDirectory("snippet-library")
            let repository = SnippetRepository(
                bundleIdentifier: "com.example.library", applicationSupportRoot: scratch.url)
            let files = [
                "toch-2.md": Snippet(name: "~toch", text: "bodyonly"),
                "你的建議是.md": Snippet(name: "你的建議是", text: "bodyonly", keyword: "~sug"),
                "aws-login-power.md": Snippet(name: "AWS login", text: "bodyonly", isEnabled: false),
                "addr.md": Snippet(name: "addr", text: "bodyonly", keyword: "~home", isPinned: true),
            ]
            try FileManager.default.createDirectory(
                at: repository.snippetsDirectory, withIntermediateDirectories: true)
            for (name, snippet) in files {
                try Data(SnippetMarkdownSerializer.serialize(snippet).utf8)
                    .write(to: repository.snippetsDirectory.appendingPathComponent(name))
            }
            store = SnippetsStore(repository: repository)
            await store.start()
            try #require(store.snippets.count == files.count)
        }

        isolated deinit { store.stop() }

        func names(matching query: String) -> [String] {
            store.libraryRows(matching: query).map(\.snippet.name)
        }
    }
}
