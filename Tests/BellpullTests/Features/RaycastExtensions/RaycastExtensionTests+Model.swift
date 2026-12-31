import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Bellpull

extension RaycastExtensionTests {
    @Test static func manifestChecks() {
        let json: [String: Any] = [
            "name": "demo", "title": "Demo", "description": "d", "author": "a",
            "icon": "icon.png", "platforms": ["macOS", "Windows"],
            "preferences": [
                ["name": "token", "type": "password", "required": true],
                // A platform-keyed default must resolve to the macOS value.
                [
                    "name": "socket", "type": "textfield",
                    "default": ["macOS": "/var/run/x.sock", "Windows": "\\\\pipe"]
                ],
                ["name": "flag", "type": "checkbox", "title": "Flag"],
                [
                    "name": "mode", "type": "dropdown", "default": "b",
                    "data": [["title": "A", "value": "a"], ["title": "B", "value": "b"]]
                ],
                [
                    "name": "editor", "type": "appPicker",
                    "default": "/System/Applications/Utilities/Terminal.app"
                ],
                ["name": "browser", "type": "appPicker"]
            ],
            "commands": [
                ["name": "search", "title": "Search", "mode": "view", "keywords": ["find"]],
                ["name": "toggle", "title": "Toggle", "mode": "no-view"],
                ["name": "bar", "title": "Bar", "mode": "menu-bar"],
                [
                    "name": "args", "title": "Args", "mode": "view",
                    "arguments": [["name": "q", "required": true, "placeholder": "Query"]]
                ]
            ]
        ]
        guard let manifest = RaycastExtensionManifest(json: json) else {
            check("manifest parses", false)
            return
        }
        check("manifest parses", true)
        check("title", manifest.title == "Demo")
        check("supports macOS", manifest.supportsMacOS)
        check("commands", manifest.commands.count == 4, "\(manifest.commands.count)")
        check("view mode", manifest.commands[0].mode == .view)
        check("no-view mode", manifest.commands[1].mode == .noView)
        check("menu-bar mode", manifest.commands[2].mode == .menuBar)
        // Extensions branch on `environment.appearance`, so the host must not report a fixed one.
        check(
            "a dark host reports dark",
            launchContext(isDarkAppearance: true).jsonString().contains("\"appearance\":\"dark\""))
        check(
            "a light host reports light",
            launchContext(isDarkAppearance: false).jsonString().contains("\"appearance\":\"light\""))
        check("keywords", manifest.commands[0].keywords == ["find"])
        check("arguments", manifest.commands[3].arguments.first?.name == "q")
        check("argument required", manifest.commands[3].arguments.first?.required == true)
        // A blank optional argument arrives as "": `Number(args.x)` is NaN for undefined.
        check(
            "unfilled arguments are completed to empty strings",
            manifest.commands[3].completeArguments([:]) == ["q": ""],
            String(describing: manifest.commands[3].completeArguments([:])))
        check(
            "provided arguments survive completion",
            manifest.commands[3].completeArguments(["q": "hi"]) == ["q": "hi"])

        let prefs = Dictionary(uniqueKeysWithValues: manifest.preferences.map { ($0.name, $0) })
        check("password kind", prefs["token"]?.kind == .password)
        check("required flagged", prefs["token"]?.required == true)
        check(
            "platform-keyed default resolves to macOS",
            prefs["socket"]?.defaultValue == .string("/var/run/x.sock"),
            String(describing: prefs["socket"]?.defaultValue))
        check(
            "checkbox with no default is false",
            prefs["flag"]?.effectiveDefault == .bool(false),
            String(describing: prefs["flag"]?.effectiveDefault))
        check("dropdown options", prefs["mode"]?.options.count == 2)
        check("dropdown default", prefs["mode"]?.effectiveDefault == .string("b"))

        // Raycast dereferences `preference.name` unconditionally, so a bare path crashes the command.
        let picked = prefs["editor"]?.runtimeValue(nil)?.jsonValue as? [String: Any]
        check(
            "an app picker resolves to an Application", picked?["name"] as? String == "Terminal",
            String(describing: picked))
        check(
            "an app picker carries its bundle id",
            picked?["bundleId"] as? String == "com.apple.Terminal", String(describing: picked))
        check("an unset app picker is absent", prefs["browser"]?.runtimeValue(nil) == nil)

        check("rejects a manifest with no commands", RaycastExtensionManifest(json: ["name": "x"]) == nil)
        check(
            "rejects a Windows-only manifest",
            RaycastExtensionManifest(
                json: [
                    "name": "w", "platforms": ["Windows"],
                    "commands": [["name": "c", "title": "C"]]
                ])?.supportsMacOS == false)
        let commands = [["name": "c", "title": "C"]]
        check(
            "the store lists an organisation's extension under its owner",
            RaycastExtensionManifest(json: ["name": "o", "author": "me", "owner": "org", "commands": commands])?
                .storeHandle == "org")
        check(
            "and anyone else's under its author",
            RaycastExtensionManifest(json: ["name": "a", "author": "me", "commands": commands])?.storeHandle
                == "me")

        // Launcher round-trip: an entry id must decode back to the same command.
        let reference = RaycastExtensionCommandRef(extensionName: "@scope/demo", commandName: "search")
        let decoded = RaycastExtensionCommandRef(entryID: reference.entryID)
        check(
            "command ref round-trips", decoded == reference,
            "\(reference.entryID) → \(String(describing: decoded))")
        check(
            "non-extension entry id is rejected",
            RaycastExtensionCommandRef(entryID: "/Applications/Mail.app") == nil)
    }

    @Test static func renderNodeChecks() {
        let json = """
            {"children":[{"id":1,"type":"__screen","props":{"active":true},"children":[
              {"id":2,"type":"List","props":{"isLoading":false,"filtering":true,
                 "actions":{"id":9,"type":"ActionPanel","props":{},"children":[]}},
               "children":[
                {"id":3,"type":"List.Item","props":{
                    "title":"Row","subtitle":"sub","keywords":["kw"],
                    "icon":{"source":"circle-16","tintColor":"raycast-green"},
                    "accessories":[{"text":"3"},{"tag":{"value":"live","color":"#ff0000"}}],
                    "due":{"$date":"2026-01-02T03:04:05.678Z"},
                    "actions":{"id":4,"type":"ActionPanel","props":{},"children":[
                       {"id":5,"type":"Action","props":{"title":"Go","onAction":{"$fn":"5:onAction"},
                          "shortcut":{"modifiers":["cmd","shift"],"key":"g"}},"children":[]},
                       {"id":6,"type":"ActionPanel.Section","props":{"title":"More"},"children":[
                          {"id":7,"type":"Action","props":{"title":"Nested","style":"destructive"},"children":[]}]}]}},
                 "children":[]}]}]}]}
            """
        guard let tree = RaycastRenderTree(json: json) else {
            check("render tree decodes", false)
            return
        }
        check("render tree decodes", true)
        check("one screen", tree.screens.count == 1)
        check("active screen resolves", tree.active?.bool("active") == true)
        check("active root is the List", tree.activeRoot?.type == "List")

        guard let list = tree.activeRoot, let item = list.children.first else {
            check("list has an item", false)
            return
        }
        check("list has an item", true)
        check("string prop", item.string("title") == "Row")
        check("bool prop", list.bool("filtering") == true)
        check("array prop", item.array("keywords").compactMap(\.stringValue) == ["kw"])
        check("nested object prop", item.object("icon")?["source"]?.stringValue == "circle-16")
        check("accessories decode", item.array("accessories").count == 2)
        // 2026-01-02T03:04:05.678Z
        let expectedDue = DateComponents(
            calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(identifier: "UTC"),
            year: 2026, month: 1, day: 2, hour: 3, minute: 4, second: 5
        ).date!
        check(
            "date prop revives",
            item.date("due").map { abs($0.timeIntervalSince(expectedDue) - 0.678) < 0.01 } == true,
            String(describing: item.date("due")))
        check("slot prop becomes a node", item.node("actions")?.type == "ActionPanel")
        check("screen-level actions slot", list.node("actions")?.id == 9)

        // A number that happens to be whole must not read back as "3.0".
        check(
            "whole numbers stringify without a decimal",
            RaycastRenderValue.number(3).stringValue == "3", RaycastRenderValue.number(3).stringValue ?? "nil")
        check("bools aren't numbers", RaycastRenderValue.bool(true).boolValue == true)
        check(
            "a plain object prop isn't mistaken for a node",
            RaycastRenderValue(json: ["type": "day", "min": 1] as [String: Any]).nodeValue == nil)

        let actions = RaycastExtensionScreen.actions(in: item.node("actions"))
        check("actions flatten across sections", actions.count == 2, "\(actions.count)")
        check("first action title", actions.first?.title == "Go")
        check("handler id survives", actions.first?.handler == "5:onAction")
        check(
            "shortcut renders as keycaps", actions.first?.shortcutCaps == ["⌘", "⇧", "G"],
            String(describing: actions.first?.shortcutCaps))
        check("loose action starts no section", actions.first?.startsSection == false)
        check("a section after loose actions starts one", actions.last?.startsSection == true)
        check("destructive style", actions.last?.isDestructive == true)
    }

    @Test static func deepLinkChecks() {
        let canonical = RaycastExtensionDeepLink.parse(
            url: URL(string: "raycast://extensions/linear/linear/create-issue")!)
        check(
            "deeplink parses owner, extension and command",
            canonical?.ownerOrAuthor == "linear" && canonical?.extensionName == "linear"
                && canonical?.commandName == "create-issue",
            String(describing: canonical))
        check(
            "deeplink prefers the scoped manifest name",
            canonical?.extensionCandidates == ["linear/linear", "linear"],
            String(describing: canonical?.extensionCandidates))

        let tiny = RaycastExtensionDeepLink.parse(
            url: URL(string: "tinycast://extensions/linear/linear/create-issue")!)
        check("deeplink mirrors raycast:// as tinycast://", tiny == canonical)
        let copied = RaycastExtensionDeepLink.url(
            extensionName: "linear/linear", commandName: "create-issue", arguments: [:], scheme: "tinycast")
        check(
            "a copied scoped deeplink parses back to its command",
            copied.flatMap(RaycastExtensionDeepLink.parse) == canonical, String(describing: copied))
        let copiedBare = RaycastExtensionDeepLink.url(
            extensionName: "demo", commandName: "search", arguments: [:], scheme: "tinycast-dev")
        check(
            "a copied bare deeplink parses back to its command",
            copiedBare.flatMap(RaycastExtensionDeepLink.parse)?.extensionCandidates == ["demo"],
            String(describing: copiedBare))
        let typed = ["query": "a & b = c + d", "tag": "café ✓"]
        let copiedTyped = RaycastExtensionDeepLink.url(
            extensionName: "demo", commandName: "search", arguments: typed, scheme: "tinycast")
        check(
            "a copied deeplink carries the arguments typed into the row",
            copiedTyped.flatMap(RaycastExtensionDeepLink.parse)?.arguments == typed, String(describing: copiedTyped))

        let bare = RaycastExtensionDeepLink.parse(url: URL(string: "raycast://extensions/demo/search")!)
        check(
            "deeplink without an owner parses",
            bare?.ownerOrAuthor == nil && bare?.extensionName == "demo"
                && bare?.commandName == "search")

        let installURL = URL(string: "raycast://extensions/linear/linear?source=webstore")!
        let install = RaycastExtensionDeepLink.Route.storeInstall(.init(handle: "linear", name: "linear"))
        check(
            "store Install routes by owner and extension",
            RaycastExtensionDeepLink.route(url: installURL) == install)
        check("store Install is never parsed as a command", RaycastExtensionDeepLink.parse(url: installURL) == nil)
        check(
            "store Install accepts the Bellpull scheme",
            RaycastExtensionDeepLink.route(
                url: URL(string: "tinycast://extensions/linear/linear?source=webstore")!) == install)
        check(
            "store Install accepts the path-based scheme",
            RaycastExtensionDeepLink.route(
                url: URL(string: "com.raycast:/extensions/linear/linear?source=webstore")!) == install)
        check(
            "store Install keeps the publisher separate from the slug",
            RaycastExtensionDeepLink.route(
                url: URL(string: "raycast://extensions/acme/demo?source=webstore")!)
                == .storeInstall(.init(handle: "acme", name: "demo")))
        check(
            "store Install decodes path and query values",
            RaycastExtensionDeepLink.route(
                url: URL(string: "raycast://extensions/ac%6De/de%6Do?source=web%73tore")!)
                == .storeInstall(.init(handle: "acme", name: "demo")))
        check(
            "store Install tolerates other query parameters and a trailing slash",
            RaycastExtensionDeepLink.route(
                url: URL(string: "raycast://extensions/linear/linear/?source=webstore&ref=popular")!)
                == install)
        check(
            "command route preserves short links",
            RaycastExtensionDeepLink.route(url: URL(string: "raycast://extensions/demo/search")!)
                == bare.map(RaycastExtensionDeepLink.Route.command))
        check(
            "a different source preserves short command links",
            RaycastExtensionDeepLink.parse(url: URL(string: "raycast://extensions/demo/search?source=shortcut")!)
                == bare)
        check(
            "webstore source preserves a fully qualified command link",
            RaycastExtensionDeepLink.parse(
                url: URL(string: "raycast://extensions/linear/linear/create-issue?source=webstore")!)
                == canonical)
        check(
            "store route rejects an incomplete Install link",
            RaycastExtensionDeepLink.route(url: URL(string: "raycast://extensions/linear?source=webstore")!) == nil)
        check(
            "store route rejects other schemes",
            RaycastExtensionDeepLink.route(
                url: URL(string: "https://extensions/linear/linear?source=webstore")!) == nil)

        let args = RaycastExtensionDeepLink.parse(
            url: URL(
                string:
                    "raycast://extensions/linear/linear/create-issue?arguments=%7B%22title%22%3A%22Triage%22%7D"
            )!)
        check(
            "deeplink decodes arguments JSON",
            args?.arguments == ["title": "Triage"], String(describing: args?.arguments))

        let coerced = RaycastExtensionDeepLink.parseArguments(#"{"q":"","n":3,"flag":true}"#)
        check(
            "deeplink coerces non-string arguments",
            coerced == ["q": "", "n": "3", "flag": "true"], String(describing: coerced))
        check(
            "deeplink treats malformed arguments as none",
            RaycastExtensionDeepLink.parseArguments("not-json") == [:])

        let full = RaycastExtensionDeepLink.parse(
            url: URL(
                string: "raycast://extensions/demo/search?fallbackText=hello&launchType=background"
            )!)
        check(
            "deeplink reads fallback text and background launch",
            full?.fallbackText == "hello" && full?.launchType == .background)

        let expectedContext: [String: RaycastRenderValue] = [
            "id": .string("note-1"), "pinned": .bool(true), "tags": .array([.string("a")])
        ]
        let encodedContext =
            #"{"id":"note-1","pinned":true,"tags":["a"]}"#
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        for name in ["context", "launchContext"] {
            let withContext = RaycastExtensionDeepLink.parse(
                url: URL(string: "raycast://extensions/demo/search?\(name)=\(encodedContext)")!)
            check(
                "deeplink decodes \(name) JSON",
                withContext?.launchContext == expectedContext,
                String(describing: withContext?.launchContext))
        }
        check(
            "deeplink treats a context that isn't an object as none",
            RaycastExtensionDeepLink.parseContext("[1]").isEmpty && RaycastExtensionDeepLink.parseContext("nope").isEmpty)

        let legacy = RaycastExtensionDeepLink.parse(
            url: URL(string: "com.raycast:/extensions/demo/search")!)
        check(
            "deeplink reads the com.raycast path form",
            legacy?.extensionName == "demo" && legacy?.commandName == "search")

        check(
            "deeplink rejects a non-extensions link",
            RaycastExtensionDeepLink.parse(url: URL(string: "raycast://confetti")!) == nil)
        check(
            "deeplink rejects other schemes",
            RaycastExtensionDeepLink.parse(url: URL(string: "https://example.com/x")!) == nil)

        check(
            "deeplink matches a scoped install by slug",
            bare?.matches(manifestName: "owner/demo") == true)
        check(
            "deeplink matches a short install from a scoped link",
            canonical?.matches(manifestName: "linear") == true)
        check(
            "deeplink rejects another extension",
            canonical?.matches(manifestName: "other/other") == false)
    }

    @Test static func navigationSearchChecks() {
        let parent = RaycastExtensionSearchState.Screen(query: "github", selection: 2)
        var search = RaycastExtensionSearchState()
        check(
            "push starts with empty search and first row", search.navigate(to: 2, current: parent) == .init())
        check("same-depth render leaves search unchanged", search.navigate(to: 2, current: .init()) == nil)
        check("pop restores parent query and row", search.navigate(to: 1, current: .init()) == parent)
        search.queryChanged(to: parent.query)
        check(
            "query landing preserves restored row", search.landingSelection(for: "github", rowCount: 4) == 2)
        check(
            "repeated landing preserves restored row",
            search.landingSelection(for: "github", rowCount: 4) == 2)
        check("fewer rows clamp restored selection", search.landingSelection(for: "github", rowCount: 1) == 0)
        check("empty parent has a valid landing", search.landingSelection(for: "github", rowCount: 0) == 0)
        search.queryChanged(to: "git")
        check("edited query lands on first row", search.landingSelection(for: "git", rowCount: 4) == 0)
        search.queryChanged(to: "github")
        check(
            "retyping old query never revives old selection",
            search.landingSelection(for: "github", rowCount: 4) == 0)

        let child = RaycastExtensionSearchState.Screen(query: "username", selection: 1)
        _ = search.navigate(to: 2, current: parent)
        _ = search.navigate(to: 3, current: child)
        check("nested pop restores immediate parent", search.navigate(to: 2, current: .init()) == child)
        check("nested pop restores root", search.navigate(to: 1, current: child) == parent)
        _ = search.navigate(to: 3, current: parent)
        check(
            "coalesced push gives skipped screen empty search",
            search.navigate(to: 2, current: .init()) == .init())
        check("coalesced push preserves root", search.navigate(to: 1, current: .init()) == parent)
        _ = search.navigate(to: 2, current: parent)
        _ = search.navigate(to: 3, current: child)
        check("multi-level pop restores root", search.navigate(to: 1, current: .init()) == parent)

        let empty = RaycastExtensionSearchState.Screen(selection: 3)
        _ = search.navigate(to: 2, current: empty)
        check("equal empty queries still restore row", search.navigate(to: 1, current: .init()) == empty)
        check("invalid depth does not change search", search.navigate(to: 0, current: parent) == nil)
        search = RaycastExtensionSearchState()
        check("new session forgets restored selection", search.landingSelection(for: "", rowCount: 4) == 0)
        check("new session has no previous parents", search.navigate(to: 1, current: child) == nil)
    }

    /// `zlib` is the one node shim with no JS-side implementation to lean on.
    @Test static func zlibChecks() {
        let payload = Data(String(repeating: "bellpull extensions ", count: 64).utf8)
        do {
            check("gzip round-trips", try RaycastExtensionZlib.gunzip(RaycastExtensionZlib.gzip(payload)) == payload)
            check("zlib round-trips", try RaycastExtensionZlib.inflate(RaycastExtensionZlib.deflate(payload)) == payload)
            check("raw deflate round-trips", try RaycastExtensionZlib.inflateRaw(RaycastExtensionZlib.deflateRaw(payload)) == payload)
            check("gzip actually compresses", try RaycastExtensionZlib.gzip(payload).count < payload.count)
        } catch {
            check("zlib round-trips", false, error.localizedDescription)
        }
        // Known-answer checks so a framing bug can't hide behind a self-consistent round-trip.
        check("crc32", RaycastExtensionZlib.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
        check("adler32", RaycastExtensionZlib.adler32(Data("123456789".utf8)) == 0x091E_01DE)
    }

    @Test static func nodeShimChecks() {
        let result = RaycastExtensionNodeShims().perform(api: "os", method: "cpus", argsJSON: "[]")
        guard
            let data = result.data(using: .utf8),
            let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            envelope["ok"] as? Bool == true,
            let processors = envelope["value"] as? [[String: Any]]
        else {
            check("os.cpus host call succeeds", false, result)
            return
        }

        check(
            "os.cpus returns every processor",
            processors.count == ProcessInfo.processInfo.processorCount,
            "\(processors.count)")
        let expectedStates = Set(["user", "nice", "sys", "idle", "irq"])
        let valid = processors.allSatisfy { processor in
            guard
                processor["model"] is String,
                processor["speed"] is NSNumber,
                let times = processor["times"] as? [String: NSNumber],
                Set(times.keys) == expectedStates
            else { return false }
            return times.values.allSatisfy { $0.doubleValue.isFinite && $0.doubleValue >= 0 }
        }
        check("os.cpus returns finite Node timing fields", valid, result)

        func value(_ method: String) -> Any? {
            let result = RaycastExtensionNodeShims().perform(api: "os", method: method, argsJSON: "[]")
            guard let data = result.data(using: .utf8),
                let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                envelope["ok"] as? Bool == true
            else { return nil }
            return envelope["value"]
        }
        let uptime = (value("uptime") as? NSNumber)?.doubleValue
        check("os.uptime returns the system uptime", uptime.map { $0 > 0 } == true)
        let freeMemory = (value("freemem") as? NSNumber)?.doubleValue
        check(
            "os.freemem returns finite bytes",
            freeMemory.map { $0.isFinite && $0 >= 0 && $0 <= Double(ProcessInfo.processInfo.physicalMemory) }
                == true)
        let loadAverages = value("loadavg") as? [NSNumber]
        check(
            "os.loadavg returns three finite values",
            loadAverages?.count == 3
                && loadAverages?.allSatisfy { $0.doubleValue.isFinite && $0.doubleValue >= 0 } == true)

        let interfaces = value("networkInterfaces") as? [[String: Any]] ?? []
        check(
            "os.networkInterfaces lists the IPv4 loopback as internal",
            interfaces.contains {
                $0["address"] as? String == "127.0.0.1" && $0["family"] as? String == "IPv4"
                    && $0["internal"] as? Bool == true && $0["cidr"] as? String == "127.0.0.1/8"
            },
            "\(interfaces)")
        check(
            "os.networkInterfaces never exposes a hardware address",
            !interfaces.isEmpty && interfaces.allSatisfy { $0["mac"] as? String == "00:00:00:00:00:00" })
        check(
            "os.networkInterfaces gives a scope ID to IPv6 addresses only",
            interfaces.allSatisfy { ($0["scopeid"] is NSNumber) == ($0["family"] as? String == "IPv6") })
    }
}
