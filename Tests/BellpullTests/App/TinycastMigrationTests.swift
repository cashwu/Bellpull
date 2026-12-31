import Foundation
import SQLite3
import Testing

@testable import Bellpull

extension AppSuite {
    @MainActor
    @Suite("Tinycast migration")
    struct TinycastMigrationTests {
        @Test(
            "E1",
            arguments: [
                ("com.cash.bellpull", "com.abueammar.tinycast"),
                ("com.cash.bellpull.dev", "com.abueammar.tinycast.dev"),
                ("com.cash.bellpull.dev.e2e", nil), ("com.cash.bellpuller", nil), (nil, nil)
            ] as [(String?, String?)])
        func eachChannelComesFromItsOwn(bundleID: String?, source: String?) {
            #expect(TinycastMigration.source(of: bundleID) == source)
        }

        @Test("E2") func everythingIsCopiedAndTheOldDataStays() throws {
            let mac = try OldMac()
            // Held open, so the row is only in the `-wal` file, as after a crash.
            let open = try mac.sqlite("ai-chats.sqlite3", "PRAGMA journal_mode=WAL; CREATE TABLE c(t);")
            defer { sqlite3_close(open) }
            sqlite3_exec(open, "INSERT INTO c VALUES('hello')", nil, nil, nil)
            try mac.write("png", to: "images/a.png")
            mac.domains.values[OldMac.source] = ["compactMode": true, "AppleLanguages": ["zh-Hant"]]
            let before = try mac.contents(of: mac.oldHome)
            let preferences = NSDictionary(dictionary: try #require(mac.domains.values[OldMac.source]))

            #expect(mac.migration.isNeeded)
            try mac.migration.run()

            #expect(try mac.column("ai-chats.sqlite3", "SELECT t FROM c") == ["hello"])
            #expect(try mac.read("images/a.png") == "png")
            #expect(mac.domains.values[OldMac.target]?["compactMode"] as? Bool == true)
            #expect(try mac.contents(of: mac.oldHome) == before)
            #expect(preferences.isEqual(to: try #require(mac.domains.values[OldMac.source])))
            #expect(!mac.migration.isNeeded)
        }

        /// A folder kept elsewhere, and a database linked into it.
        @Test("E2") func whatALinkLeadsToStaysAsItIs() throws {
            let mac = try OldMac()
            let image = mac.oldHome.path + "/images/a.png"
            sqlite3_close(
                try mac.sqlite(
                    "clipboard.sqlite3",
                    "CREATE TABLE items(kind TEXT, text TEXT, image_path TEXT);"
                        + "INSERT INTO items VALUES('image', NULL, '\(image)');"))
            try mac.write(#"{"path":"\#(image)"}"#, to: "a.json")
            let files = FileManager.default
            let real = mac.support.appending(path: "Elsewhere")
            let database = mac.support.appending(path: "clipboard.sqlite3")
            try files.moveItem(at: mac.oldHome.appending(path: "clipboard.sqlite3"), to: database)
            try files.createSymbolicLink(
                at: mac.oldHome.appending(path: "clipboard.sqlite3"), withDestinationURL: database)
            try files.moveItem(at: mac.oldHome, to: real)
            try files.createSymbolicLink(at: mac.oldHome, withDestinationURL: real)
            let before = [try Data(contentsOf: real.appending(path: "a.json")), try Data(contentsOf: database)]

            try mac.migration.run()

            #expect(
                [try Data(contentsOf: real.appending(path: "a.json")), try Data(contentsOf: database)]
                    == before)
            #expect(try mac.read("a.json").contains(mac.home.path))
            #expect(throws: (any Error).self) { try files.destinationOfSymbolicLink(atPath: mac.home.path) }
        }

        @Test("E3") func dataThatIsAlreadyHereIsKept() throws {
            let mac = try OldMac()
            try mac.write("old", to: "onboarded")
            try mac.write("new", to: "onboarded", in: mac.home)
            #expect(!mac.migration.isNeeded)
        }

        @Test func aMacWithoutTinycastHasNothingToCopy() throws {
            let mac = try OldMac()
            #expect(!mac.migration.isNeeded)
        }

        @Test("E4") func anEmptyFolderDoesNotCountAsData() throws {
            let mac = try OldMac()
            try mac.write("old", to: "onboarded")
            try FileManager.default.createDirectory(at: mac.home, withIntermediateDirectories: true)
            #expect(mac.migration.isNeeded)
            try mac.migration.run()
            #expect(try mac.read("onboarded") == "old")
        }

        @Test("E5") func dataTheUserDeletedLaterDoesNotComeBack() throws {
            let mac = try OldMac()
            try mac.write("old", to: "onboarded")
            try mac.migration.run()
            try FileManager.default.removeItem(at: mac.home)
            #expect(!mac.migration.isNeeded)
        }

        @Test("E6") func pathsIntoTheOldFolderFollow() throws {
            let mac = try OldMac()
            let old = mac.oldHome.path
            let new = mac.home.path
            let snippet = "/Snippets/Sign-off.md"
            let lookalike = old + ".beta/keep"
            sqlite3_close(
                try mac.sqlite(
                    "clipboard.sqlite3",
                    """
                    CREATE TABLE items(kind TEXT, text TEXT, image_path TEXT);
                    INSERT INTO items VALUES('image', NULL, '\(old)/images/a.png'),
                      ('file', '\(old)/run.sh', NULL), ('text', '\(old)/run.sh', NULL),
                      ('file', '\(lookalike)', NULL);
                    """))
            let encodedOld = old.replacing(" ", with: "%20")
            sqlite3_close(
                try mac.sqlite(
                    "quicklinks.sqlite3",
                    """
                    CREATE TABLE quicklinks(link TEXT);
                    INSERT INTO quicklinks VALUES('file://\(encodedOld)/Read%20Me.pdf');
                    """))
            try mac.write(#"{"snippet:\#(old)\#(snippet)":3}"#, to: "launcher-ranking.json")
            try mac.write(
                #"{"folder":"\#(old.replacing("/", with: "\\/"))\/x"}"#, to: "raycast-extension-support/a/b.json")
            try mac.write(#"{"path":"\#(old)/x"}"#, to: "raycast-extensions/a/package.json")
            try mac.write(#"{"path":"\#(old)/x"}"#, to: "FolderSync/state.json")
            let command = try JSONEncoder().encode(["command": "sh '\(old)/run.sh'"])
            mac.domains.values[OldMac.source] = [
                "hotkey.snippet." + old + snippet: "{}", "favorites": ["snippet:" + old + snippet],
                "tilde": "~/Library/Application Support/\(OldMac.source)/x",
                "shell": #"cd ~/Library/Application\ Support/\#(OldMac.source)"#,
                "customCommands": command, "lookalike": lookalike
            ]

            try mac.migration.run()

            #expect(
                try mac.column("clipboard.sqlite3", "SELECT image_path FROM items WHERE kind = 'image'")
                    == [new + "/images/a.png"])
            #expect(
                try mac.column("clipboard.sqlite3", "SELECT text FROM items WHERE kind = 'file'")
                    == [new + "/run.sh", lookalike])
            #expect(
                try mac.column("clipboard.sqlite3", "SELECT text FROM items WHERE kind = 'text'")
                    == [old + "/run.sh"])
            #expect(
                try mac.column("quicklinks.sqlite3", "SELECT link FROM quicklinks")
                    == ["file://" + new.replacing(" ", with: "%20") + "/Read%20Me.pdf"])
            #expect(try mac.read("launcher-ranking.json") == #"{"snippet:\#(new)\#(snippet)":3}"#)
            let support = try JSONDecoder().decode(
                [String: String].self, from: Data(try mac.read("raycast-extension-support/a/b.json").utf8))
            #expect(support["folder"] == new + "/x")
            #expect(try mac.read("raycast-extensions/a/package.json").contains(old))
            #expect(try mac.read("FolderSync/state.json").contains(old))
            let preferences = try #require(mac.domains.values[OldMac.target])
            #expect(preferences["hotkey.snippet." + new + snippet] as? String == "{}")
            #expect(preferences["favorites"] as? [String] == ["snippet:" + new + snippet])
            #expect(
                preferences["tilde"] as? String == "~/Library/Application Support/\(OldMac.target)/x")
            #expect(
                preferences["shell"] as? String
                    == #"cd ~/Library/Application\ Support/\#(OldMac.target)"#)
            let stored = try JSONDecoder().decode(
                [String: String].self, from: try #require(preferences["customCommands"] as? Data))
            #expect(stored["command"] == "sh '\(new)/run.sh'")
            #expect(preferences["lookalike"] as? String == lookalike)
        }

        @Test("E7") func anInterruptedCopyStartsOver() throws {
            let mac = try OldMac()
            try mac.write("latest", to: "note")
            let staging = mac.support.appending(path: OldMac.target + ".migrating")
            try mac.write("stale", to: "note", in: staging)
            try mac.write("stale", to: "gone", in: staging)
            mac.domains.values[OldMac.target] = ["interfaceSize": "stale", "own": 1]
            mac.domains.values[OldMac.source] = ["interfaceSize": "latest"]

            #expect(mac.migration.isNeeded)
            try mac.migration.run()

            #expect(try mac.read("note") == "latest")
            #expect(!FileManager.default.fileExists(atPath: mac.home.appending(path: "gone").path))
            #expect(!FileManager.default.fileExists(atPath: staging.path))
            #expect(mac.domains.values[OldMac.target]?["interfaceSize"] as? String == "latest")
            #expect(mac.domains.values[OldMac.target]?["own"] as? Int == 1)
        }

        @Test("E8") func aBrokenDatabaseHoldsNothingUp() throws {
            let mac = try OldMac()
            try mac.write(String(repeating: "not a database ", count: 200), to: "clipboard.sqlite3")
            // Without its table, as an older version could leave it.
            sqlite3_close(try mac.sqlite("quicklinks.sqlite3", "CREATE TABLE other(a);"))
            try mac.write("note", to: "note")
            try mac.migration.run()
            #expect(try mac.read("clipboard.sqlite3").hasPrefix("not a database"))
            #expect(try mac.read("note") == "note")
        }

        @Test func aCopyThatFailsLeavesNothingBehind() throws {
            let mac = try OldMac()
            try mac.write("secret", to: "note")
            let note = mac.oldHome.appending(path: "note")
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: note.path)
            #expect(throws: (any Error).self) { try mac.migration.run() }
            #expect(!FileManager.default.fileExists(atPath: mac.home.path))
            #expect(mac.domains.values[OldMac.target] == nil)
            #expect(mac.migration.isNeeded)
        }
    }

    /// The questions, in the order they come.
    @MainActor
    @Suite("Tinycast migration session")
    struct TinycastMigrationSessionTests {
        private final class Log { var events: [String] = [] }

        private func run(
            isRunning: Bool, quits: [Bool] = [true], failures: Int = 0, asks: Bool = true,
            retries: Bool = true, startsWhileFailing: Bool = false, endsLate: Bool = false
        ) async -> (isDone: Bool, events: [String]) {
            let log = Log()
            var isRunning = isRunning
            var quits = quits[...]
            var failures = failures
            let session = TinycastMigrationSession(
                isSourceRunning: { isRunning },
                quitSource: {
                    log.events.append("quit")
                    let isGone = quits.popFirst() ?? true
                    if isGone { isRunning = false }
                    return isGone
                },
                migrate: {
                    log.events.append(isRunning ? "copy while running" : "copy")
                    failures -= 1
                    if failures >= 0 { throw CocoaError(.fileWriteOutOfSpace) }
                },
                asksToQuitSource: {
                    log.events.append("ask")
                    return asks
                },
                asksToRetry: { error in
                    log.events.append(error == nil ? "still running" : "failed")
                    if error == nil, endsLate { isRunning = false }
                    if error != nil, startsWhileFailing { isRunning = true }
                    return retries
                })
            return (await session.run(), log.events)
        }

        @Test("E9") func decliningChangesNothing() async {
            let result = await run(isRunning: true, asks: false)
            #expect(!result.isDone)
            #expect(result.events == ["ask"])
        }

        @Test("E10") func tinycastEndsBeforeTheCopy() async {
            let result = await run(isRunning: true)
            #expect(result.isDone)
            #expect(result.events == ["ask", "quit", "copy"])
        }

        @Test("E11") func eachFailureCanBeTriedAgain() async {
            let stuck = await run(isRunning: true, quits: [false, true])
            #expect(stuck.isDone)
            #expect(stuck.events == ["ask", "quit", "still running", "quit", "copy"])
            let full = await run(isRunning: false, failures: 1)
            #expect(full.isDone)
            #expect(full.events == ["copy", "failed", "copy"])
        }

        @Test("E10") func aTinycastOpenedDuringAFailureIsAskedAboutToo() async {
            let agreed = await run(isRunning: false, failures: 1, startsWhileFailing: true)
            #expect(agreed.isDone)
            #expect(agreed.events == ["copy", "failed", "ask", "quit", "copy"])
            let declined = await run(isRunning: false, failures: 1, asks: false, startsWhileFailing: true)
            #expect(!declined.isDone)
            #expect(declined.events == ["copy", "failed", "ask"])
            // Agreeing once says nothing about a Tinycast opened later.
            let again = await run(isRunning: true, failures: 1, startsWhileFailing: true)
            #expect(again.events == ["ask", "quit", "copy", "failed", "ask", "quit", "copy"])
            let late = await run(
                isRunning: true, quits: [false, true], failures: 1, startsWhileFailing: true, endsLate: true)
            #expect(
                late.events == [
                    "ask", "quit", "still running", "copy", "failed", "ask", "quit", "copy"
                ])
        }

        @Test("E11") func givingUpCopiesNothingMore() async {
            let stuck = await run(isRunning: true, quits: [false], retries: false)
            #expect(!stuck.isDone)
            #expect(stuck.events == ["ask", "quit", "still running"])
            let full = await run(isRunning: false, failures: 1, retries: false)
            #expect(!full.isDone)
            #expect(full.events == ["copy", "failed"])
        }
    }
}

/// A scratch Library that Tinycast used, with its preference domains in memory.
@MainActor
private final class OldMac {
    static let source = "com.abueammar.tinycast"
    static let target = "com.cash.bellpull"

    final class Domains { var values: [String: [String: Any]] = [:] }

    let domains = Domains()
    private let scratch: ScratchDirectory

    init() throws { scratch = try ScratchDirectory("tinycast-migration") }

    var support: URL { scratch.url.appending(path: "Application Support", directoryHint: .isDirectory) }
    var oldHome: URL { support.appending(path: Self.source, directoryHint: .isDirectory) }
    var home: URL { support.appending(path: Self.target, directoryHint: .isDirectory) }

    var migration: TinycastMigration {
        TinycastMigration(
            source: Self.source, target: Self.target, library: scratch.url,
            preferences: .init(
                read: { [domains] in domains.values[$0] }, write: { [domains] in domains.values[$1] = $0 }))
    }

    func write(_ text: String, to path: String, in folder: URL? = nil) throws {
        let url = (folder ?? oldHome).appending(path: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func read(_ path: String) throws -> String {
        try String(contentsOf: home.appending(path: path), encoding: .utf8)
    }

    /// Every file but SQLite's `-shm`, which any reader touches.
    func contents(of folder: URL) throws -> [String: Data] {
        let names = try FileManager.default.subpathsOfDirectory(atPath: folder.path)
        return names.reduce(into: [:]) { result, name in
            guard !name.hasSuffix("-shm") else { return }
            result[name] = try? Data(contentsOf: folder.appending(path: name))
        }
    }

    func sqlite(_ name: String, _ script: String) throws -> OpaquePointer? {
        try FileManager.default.createDirectory(at: oldHome, withIntermediateDirectories: true)
        var db: OpaquePointer?
        try #require(sqlite3_open(oldHome.appending(path: name).path, &db) == SQLITE_OK)
        try #require(sqlite3_exec(db, script, nil, nil, nil) == SQLITE_OK)
        return db
    }

    func column(_ name: String, _ query: String) throws -> [String?] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        try #require(sqlite3_open(home.appending(path: name).path, &db) == SQLITE_OK)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        try #require(sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK)
        var values: [String?] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            values.append(sqlite3_column_text(statement, 0).map { String(cString: $0) })
        }
        return values
    }
}
