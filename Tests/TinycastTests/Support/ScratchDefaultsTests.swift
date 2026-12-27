import Foundation
import Testing

@Suite("Scratch Defaults")
struct ScratchDefaultsTests {
    private func plist(of scratch: ScratchDefaults) -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Preferences/\(scratch.name).plist")
    }

    @Test("What a test sets never reaches the preferences folder")
    func nothingIsWrittenToDisk() throws {
        let scratch = try ScratchDefaults("scratch")
        scratch.defaults.set("value", forKey: "key")
        CFPreferencesAppSynchronize(scratch.name as CFString)
        #expect(scratch.defaults.string(forKey: "key") == "value")
        #expect(!FileManager.default.fileExists(atPath: plist(of: scratch).path))
    }

    @Test("Every typed setter and getter shares the same values")
    func typedValuesAreReadBack() throws {
        let defaults = try ScratchDefaults("scratch").defaults
        defaults.set(true, forKey: "bool")
        defaults.set(3, forKey: "integer")
        defaults.set(1.5, forKey: "double")
        defaults.set(Data([1]), forKey: "data")
        defaults.set(["x"], forKey: "array")
        defaults.set(["x": 1], forKey: "dictionary")
        defaults.set(URL(filePath: "/tmp/x"), forKey: "url")
        #expect(defaults.bool(forKey: "bool"))
        #expect(defaults.integer(forKey: "integer") == 3)
        #expect(defaults.double(forKey: "double") == 1.5)
        #expect(defaults.data(forKey: "data") == Data([1]))
        #expect(defaults.stringArray(forKey: "array") == ["x"])
        #expect(defaults.dictionary(forKey: "dictionary") as? [String: Int] == ["x": 1])
        #expect(defaults.url(forKey: "url")?.path == "/tmp/x")
    }

    @Test("The domain holds only what was set, while a plain read falls through to the global one")
    func theDomainIsSeparateFromTheGlobalOne() throws {
        let scratch = try ScratchDefaults("scratch")
        // Launch arguments, such as the language the tests run in, win over any domain.
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain) ?? [:]
        let (key, value) = try #require(
            global.lazy.compactMap { key, value in (value as? String).map { (key, $0) } }
                .first { arguments[$0.0] == nil })
        #expect(scratch.defaults.string(forKey: key) == value)
        #expect(scratch.defaults.persistentDomain(forName: scratch.name)?.isEmpty ?? true)

        scratch.defaults.set("own", forKey: key)
        #expect(scratch.defaults.string(forKey: key) == "own")
        #expect(
            scratch.defaults.persistentDomain(forName: scratch.name) as? [String: String] == [key: "own"])

        scratch.defaults.removeObject(forKey: key)
        #expect(scratch.defaults.string(forKey: key) == value)
        scratch.defaults.set("x", forKey: "cleared")
        scratch.defaults.set(nil, forKey: "cleared")
        #expect(scratch.defaults.object(forKey: "cleared") == nil)
    }

    @Test("A launch argument wins over what was set, which stays in the domain")
    func launchArgumentsWin() throws {
        let scratch = try ScratchDefaults("scratch")
        // Xcode passes the language; the SwiftPM runner may pass nothing.
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        for (key, value) in arguments {
            scratch.defaults.set("own", forKey: key)
            #expect(scratch.defaults.object(forKey: key) as? NSObject == value as? NSObject)
            #expect(scratch.defaults.persistentDomain(forName: scratch.name)?[key] as? String == "own")
        }
    }

    @Test("Setting and removing a value are announced before they return")
    func changesAreAnnounced() async throws {
        let scratch = try ScratchDefaults("scratch")
        await confirmation(expectedCount: 2) { announced in
            let token = NotificationCenter.default.addObserver(
                forName: UserDefaults.didChangeNotification, object: scratch.defaults, queue: nil
            ) { _ in announced() }
            scratch.defaults.set(1, forKey: "key")
            scratch.defaults.removeObject(forKey: "key")
            NotificationCenter.default.removeObserver(token)
        }
    }
}
