import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Bellpull

extension RaycastExtensionTests {
    @MainActor
    @Test static func runtimeChecks() async {
        let (runtime, host, recorder) = makeRuntime()
        do {
            try await runtime.boot(
                config: .current(supportDirectory: FileManager.default.temporaryDirectory))
            check("runtime boots in JavaScriptCore", true)
        } catch {
            check("runtime boots in JavaScriptCore", false, error.localizedDescription)
            return
        }

        let command = """
            "use strict";
            const { List, ActionPanel, Action, Icon, showToast, Toast } = require("@raycast/api");
            const React = require("react");
            const path = require("node:path");
            const os = require("node:os");
            const crypto = require("node:crypto");
            const { fileURLToPath, pathToFileURL } = require("node:url");
            const util = require("node:util");
            const h = React.createElement;
            module.exports.default = function Command() {
              const [count, setCount] = React.useState(0);
              const [derived, setDerived] = React.useState("pending");
              React.useEffect(() => {
                const timer = setTimeout(() => setCount(1), 20);
                crypto.pbkdf2("foobar", "foobarbazzybaz", 1e5, 64, "sha512", (error, key) =>
                  setDerived(error ? error.message : key.toString("hex").slice(0, 16)));
                showToast({ style: Toast.Style.Success, title: "hello" });
                return () => clearTimeout(timer);
              }, []);
              const digest = crypto.createHash("sha256").update("abc").digest("hex").slice(0, 8);
              const cpu = os.cpus()[0];
              const cpuTimes = Object.values(cpu.times).every(Number.isFinite) ? "cpu=ok" : "cpu=bad";
              // AbortSignal's statics, the brand node-fetch checks, and url.parse's legacy `path`.
              const abortable = [
                typeof AbortSignal.timeout, typeof AbortSignal.abort, typeof AbortSignal.any,
                String(AbortSignal.timeout(5e3).aborted), AbortSignal.abort().reason.name,
                Object.getPrototypeOf(AbortSignal.abort()).constructor.name,
                Object.prototype.toString.call(AbortSignal.abort()),
                require("node:url").parse("https://a.test/ajax.php?f=list").path,
              ].join(",");
              const errorCode = (callback) => {
                try { callback(); return "none"; } catch (error) { return error.code; }
              };
              const errorMessage = (callback) => {
                try { callback(); return "none"; } catch (error) { return error.message; }
              };
              const filePaths = [
                fileURLToPath("file:///Applications/Bellpull%20Beta.app"),
                fileURLToPath(pathToFileURL("/tmp/a#b.png")),
                pathToFileURL("/tmp/My Image.png").href,
                errorCode(() => fileURLToPath("file:///tmp/a%2Fb")),
                errorCode(() => fileURLToPath("file://example.com/tmp/a")),
                errorCode(() => fileURLToPath("https://example.com/a")),
              ].join("\\n");
              // execa and undici read all of these at module scope; each was once a TypeError.
              const debug = util.debuglog("execa");
              const utilShim = [
                typeof debug, String(debug.enabled), String(debug("ignored")),
                util.stripVTControlCharacters("\\u001B[31mred\\u001B[39m"),
                util.formatWithOptions({ colors: true }, "%s=%d", "n", 2),
                String(util.inspect.custom === Symbol.for("nodejs.util.inspect.custom")),
                typeof util.aborted(AbortSignal.abort()).then,
              ].join(",");
              // Bitwarden derives its session hash and caches the vault through exactly these calls.
              const encrypter = crypto.createCipheriv("aes-256-cbc", "k".repeat(32), "i".repeat(16));
              const encrypted = Buffer.concat([encrypter.update("hello bellpull"), encrypter.final()]);
              const decrypter = crypto.createDecipheriv("aes-256-cbc", "k".repeat(32), Buffer.from("i".repeat(16)));
              const ecb = crypto.createCipheriv("aes-128-ecb", Buffer.alloc(16, 1), null).setAutoPadding(false);
              const gcmKey = Buffer.alloc(32, 7);
              const gcmSeal = (iv, aad) => {
                const cipher = crypto.createCipheriv("aes-256-gcm", gcmKey, iv);
                if (aad) cipher.setAAD(aad);
                const ciphertext = Buffer.concat([cipher.update("hello gcm"), cipher.final()]);
                return { ciphertext, tag: cipher.getAuthTag() };
              };
              const gcmOpen = (iv, sealed, aad) => {
                const decipher = crypto.createDecipheriv("aes-256-gcm", gcmKey, iv);
                if (aad) decipher.setAAD(aad);
                decipher.setAuthTag(sealed.tag);
                return Buffer.concat([decipher.update(sealed.ciphertext), decipher.final()]).toString("utf8");
              };
              const shortNonce = gcmSeal(Buffer.from("gcm-nonce-12"));
              // A 16-byte nonce proves CryptoKit derives a long GCM nonce the way Node does.
              const longNonce = gcmSeal(Buffer.alloc(16, 9), Buffer.from("header"));
              const cipherShim = [
                crypto.pbkdf2Sync("password", "salt", 1000, 16, "sha512").toString("hex"),
                crypto.pbkdf2Sync("", "", 1, 8, "SHA-256").toString("hex"),
                crypto.createCipheriv("aes-256-cbc", "k".repeat(32), "i".repeat(16)).final("hex"),
                encrypted.toString("hex"),
                decrypter.update(encrypted.toString("hex"), "hex", "utf8") + decrypter.final("utf8"),
                ecb.update(Buffer.alloc(16, 2)).toString("hex") + ecb.final("hex"),
                errorCode(() => {
                  const wrong = crypto.createDecipheriv("aes-256-cbc", "k".repeat(32), "i".repeat(16));
                  wrong.update(Buffer.alloc(16));
                  wrong.final();
                }),
                errorCode(() => crypto.createCipheriv("aes-256-cbc", "short", "i".repeat(16))),
                errorCode(() => crypto.pbkdf2Sync("p", "s", 1, 8, "nope")),
                shortNonce.tag.toString("hex") + ":" + shortNonce.ciphertext.toString("hex"),
                longNonce.tag.toString("hex") + ":" + longNonce.ciphertext.toString("hex"),
                gcmOpen(Buffer.alloc(16, 9), longNonce, Buffer.from("header")),
                errorMessage(() => gcmOpen(Buffer.alloc(16, 9), longNonce)),
                derived,
              ].join(",");
              return h(List, { navigationTitle: "Synthetic", isLoading: false },
                h(List.Item, {
                  title: "count=" + count,
                  subtitle: path.join("/a/b", "../c"),
                  icon: Icon.Circle,
                  accessories: [
                    { text: digest }, { text: abortable }, { text: filePaths },
                    { text: cpuTimes }, { text: cipherShim }, { text: utilShim },
                  ],
                  actions: h(ActionPanel, null,
                    h(Action, { title: "Bump", onAction: () => setCount((v) => v + 10) }))
                }));
            };
            """
        await runtime.start(
            session: "s1", code: command, file: URL(fileURLWithPath: "/tmp/synthetic.js"),
            mode: .view, context: launchContext())
        await settle(until: {
            guard let tree = recorder.trees.last else { return false }
            let item = RaycastExtensionScreen(tree: tree, query: "").items.first
            let crypto = accessoryLabel(
                item?.node.array("accessories").dropFirst(4).first)
            return item?.node.string("title") == "count=1" && host.toasts == ["hello"]
                && crypto?.hasSuffix(",6cba6dd1d44f53a3") == true
        })

        check("no failures", recorder.failures.isEmpty, recorder.failures.joined(separator: "\n"))
        check("rendered at least once", !recorder.trees.isEmpty)

        guard var screen = recorder.trees.last.map({ RaycastExtensionScreen(tree: $0, query: "") }) else {
            check("screen builds from the live tree", false)
            return
        }
        check("screen builds from the live tree", true)
        check("navigation title", screen.navigationTitle == "Synthetic")
        check(
            "timer fired and re-rendered",
            screen.items.first?.node.string("title") == "count=1",
            screen.items.first?.node.string("title") ?? "nil")
        check(
            "node path shim", screen.items.first?.node.string("subtitle") == "/a/c",
            screen.items.first?.node.string("subtitle") ?? "nil")
        check(
            "crypto shim",
            accessoryLabel(screen.items.first?.node.array("accessories").first)
                == "ba7816bf",
            String(describing: screen.items.first?.node.array("accessories").first))
        check(
            "os.cpus crosses the synchronous host bridge",
            accessoryLabel(
                screen.items.first?.node.array("accessories").dropFirst(3).first) == "cpu=ok",
            String(describing: screen.items.first?.node.array("accessories")))
        check("toast reached the host", host.toasts == ["hello"], host.toasts.joined(separator: ","))
        check(
            "AbortSignal survives node-fetch's brand checks, and url.parse keeps its path",
            accessoryLabel(
                screen.items.first?.node.array("accessories").dropFirst().first)
                == "function,function,function,false,AbortError,AbortSignal,"
                + "[object AbortSignal],/ajax.php?f=list",
            String(describing: screen.items.first?.node.array("accessories").dropFirst().first))
        check(
            "fileURLToPath decodes a path and rejects an unusable URL",
            accessoryLabel(
                screen.items.first?.node.array("accessories").dropFirst(2).first)
                == "/Applications/Bellpull Beta.app\n/tmp/a#b.png\n"
                + "file:///tmp/My%20Image.png\n"
                + "ERR_INVALID_FILE_URL_PATH\nERR_INVALID_FILE_URL_HOST\n"
                + "ERR_INVALID_URL_SCHEME",
            String(describing: screen.items.first?.node.array("accessories").dropFirst(2).first))
        check(
            "crypto shim derives PBKDF2 keys, round-trips AES and authenticates GCM like Node",
            accessoryLabel(
                screen.items.first?.node.array("accessories").dropFirst(4).first)
                == "afe6c5530785b6cc6b1c6453384731bd,f7ce0b653d2d72a4,5d11c49af18b4b3e482508362bd2c857,"
                + "cf07ea690144fc318e51eba7a0c4095f,"
                + "hello bellpull,17d614f379a9359077e95577fd31c20a,ERR_OSSL_BAD_DECRYPT,"
                + "ERR_CRYPTO_INVALID_KEYLEN,ERR_CRYPTO_INVALID_DIGEST,"
                + "875a7af65e66ba29298577f2c937c48b:589dd2d6d2696c5310,"
                + "749e7f715a23139cbfa9b3259ab594e1:aaefe159005653143a,hello gcm,"
                + "Unsupported state or unable to authenticate data,6cba6dd1d44f53a3",
            String(describing: screen.items.first?.node.array("accessories").dropFirst(4).first))
        check(
            "util shim answers debuglog, stripVTControlCharacters, aborted and inspect.custom",
            accessoryLabel(screen.items.first?.node.array("accessories").last)
                == "function,false,undefined,red,n=2,true,function",
            String(describing: screen.items.first?.node.array("accessories").last))

        let actions = RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: 0))
        check("action is dispatchable", actions.first?.handler != nil)
        if let handler = actions.first?.handler {
            await runtime.dispatch(
                session: "s1", handler: handler,
                payload: RaycastExtensionRuntime.jsonString(from: []))
            await settle(until: {
                recorder.trees.last.map {
                    RaycastExtensionScreen(tree: $0, query: "").items.first?.node.string("title")
                }
                    == "count=11"
            })
            screen = RaycastExtensionScreen(tree: recorder.trees.last!, query: "")
            check(
                "action re-rendered the row",
                screen.items.first?.node.string("title") == "count=11",
                screen.items.first?.node.string("title") ?? "nil")
        }

        // Command arguments must reach `props.arguments`, and the bag must exist even when empty.
        let (withArguments, _, argumentRecorder) = makeRuntime()
        try? await withArguments.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        let argumentCommand = #"""
            "use strict";
            const { Detail } = require("@raycast/api");
            const React = require("react");
            module.exports.default = function (props) {
              const bag = props.arguments;
              return React.createElement(Detail, {
                markdown: [bag.hours, bag.minutes, Object.keys(bag).length, props.launchType].join("|"),
              });
            };
            """#
        await withArguments.start(
            session: "sA", code: argumentCommand, file: URL(fileURLWithPath: "/tmp/args.js"),
            mode: .view, context: launchContext(arguments: ["hours": "0", "minutes": "5"]))
        await settle()
        let argumentMarkdown = argumentRecorder.trees.last?.activeRoot?.string("markdown") ?? ""
        check(
            "launch arguments reach props.arguments", argumentMarkdown == "0|5|2|userInitiated",
            argumentMarkdown)
        await withArguments.stop(session: "sA")

        // React's scheduler drives commits through `setTimeout`, shared across sessions.
        let (pending, _, pendingRecorder) = makeRuntime()
        try? await pending.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        let tickingCommand = #"""
            "use strict";
            const { List } = require("@raycast/api");
            const React = require("react");
            module.exports.default = function Command() {
              const [tick, setTick] = React.useState(0);
              React.useEffect(() => {
                const id = setInterval(() => setTick((v) => v + 1), 40);
                return () => clearInterval(id);
              }, []);
              return React.createElement(List, null,
                React.createElement(List.Item, { key: "t", title: "tick=" + tick }));
            };
            """#
        await pending.start(
            session: "p1", code: tickingCommand, file: URL(fileURLWithPath: "/tmp/tick.js"),
            mode: .view, context: launchContext())
        await settle(70)
        await pending.stop(session: "p1")
        pending.shutdown()
        let pendingRerun = Recorder()
        pending.setDelegate(pendingRerun)
        try? await pending.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        await pending.start(
            session: "p2", code: tickingCommand, file: URL(fileURLWithPath: "/tmp/tick.js"),
            mode: .view, context: launchContext())
        await settle(150)
        check(
            "a re-run after stopping mid-timer still renders",
            !pendingRerun.trees.isEmpty,
            "first run rendered \(pendingRecorder.trees.count)×; "
                + pendingRerun.failures.joined(separator: "|"))
        await pending.stop(session: "p2")

        await runtime.stop(session: "s1")
        let rerunRecorder = Recorder()
        runtime.setDelegate(rerunRecorder)
        await runtime.start(
            session: "s1b", code: command, file: URL(fileURLWithPath: "/tmp/synthetic.js"),
            mode: .view, context: launchContext())
        await settle()
        check(
            "a second run in the same runtime renders",
            !rerunRecorder.trees.isEmpty, rerunRecorder.failures.joined(separator: "|"))
        check(
            "the second run's timers still fire",
            rerunRecorder.trees.last
                .map { RaycastExtensionScreen(tree: $0, query: "").items.first?.node.string("title") == "count=1" }
                == true,
            rerunRecorder.trees.last
                .flatMap { RaycastExtensionScreen(tree: $0, query: "").items.first?.node.string("title") }
                ?? "no tree")
        await runtime.stop(session: "s1b")
        runtime.setDelegate(recorder)

        let (headless, headlessHost, headlessRecorder) = makeRuntime()
        try? await headless.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        await headless.start(
            session: "s2",
            code: """
                "use strict";
                const api = require("@raycast/api");
                module.exports.default = async function () {
                  await api.showHUD("done");
                };
                """,
            file: URL(fileURLWithPath: "/tmp/headless.js"), mode: .noView,
            context: launchContext(mode: .noView))
        await settle()
        check("no-view command finished", headlessRecorder.finished, headlessRecorder.failures.joined())
        check("no-view HUD reached the host", headlessHost.huds == ["done"])
        await headless.stop(session: "s2")

        // A throwing command surfaces its error rather than taking the runtime down.
        let (failing, _, failingRecorder) = makeRuntime()
        try? await failing.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        await failing.start(
            session: "s3",
            code: #"module.exports.default = function () { throw new Error("kaboom"); };"#,
            file: URL(fileURLWithPath: "/tmp/bad.js"), mode: .view, context: launchContext())
        await settle()
        check(
            "a throwing command reports a failure",
            failingRecorder.failures.contains { $0.contains("kaboom") },
            failingRecorder.failures.joined(separator: "|"))
        await failing.stop(session: "s3")

        await swiftHelperChecks()
        await processKillChecks()
        await stdioDescriptorChecks()
        zlibChecks()
    }

    @MainActor
    @Test static func bundledModuleChecks() async {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ext-bundled-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source", isDirectory: true)
        let package = source.appendingPathComponent("node_modules/bundled", isDirectory: true)
        let (runtime, _, recorder) = makeRuntime()
        defer { runtime.shutdown() }
        do {
            try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
            let manifest =
                #"{"name":"fixture","title":"Fixture","commands":[{"name":"main","title":"Main","mode":"view"}]}"#
            try Data(manifest.utf8).write(to: source.appendingPathComponent("package.json"))
            let command = #"""
                const React = require("react");
                const { Detail } = require("@raycast/api");
                const value = require("bundled");
                module.exports.default = () => React.createElement(Detail, { markdown: String(value) });
                """#
            try Data(command.utf8).write(to: source.appendingPathComponent("main.js"))
            try Data(#"{"exports":{".":"./index.js","./data":"./data.json"}}"#.utf8)
                .write(to: package.appendingPathComponent("package.json"))
            try Data(#"module.exports = require("bundled/data").value + 1;"#.utf8)
                .write(to: package.appendingPathComponent("index.js"))
            try Data(#"{"value":41}"#.utf8).write(to: package.appendingPathComponent("data.json"))
            let installed = try RaycastExtensionCatalog.install(
                from: source, in: base.appendingPathComponent("installed"), excluding: .none)
            let file = installed.directory.appendingPathComponent("main.js")
            try await runtime.boot(config: .current(supportDirectory: base))
            await runtime.start(
                session: "bundled", code: try String(contentsOf: file, encoding: .utf8), file: file,
                mode: .view, context: launchContext())
            await settle(until: { recorder.trees.last?.activeRoot?.string("markdown") == "42" })
            check(
                "installed packages resolve in JavaScriptCore",
                recorder.trees.last?.activeRoot?.string("markdown") == "42")
            check(
                "bundled packages report no native runtime failures", recorder.failures.isEmpty,
                recorder.failures.joined())
            await runtime.stop(session: "bundled")
        } catch {
            check("bundled module fixture completes", false, String(describing: error))
        }
    }

    @MainActor
    @Test static func navigationSearchRuntimeChecks() async {
        let (runtime, host, recorder) = makeRuntime()
        defer { runtime.shutdown() }
        do {
            try await runtime.boot(config: .current(supportDirectory: URL(fileURLWithPath: "/tmp")))
        } catch {
            check("navigation runtime boots", false, "\(error)")
            return
        }
        let command = """
            const { createElement: h } = require("react");
            const { List, ActionPanel, Action, useNavigation } = require("@raycast/api");
            function Details() {
              return h(List, null,
                h(List.Item, { title: "Username" }), h(List.Item, { title: "Password" }));
            }
            exports.default = function Command() {
              const { push } = useNavigation();
              return h(List, null, h(List.Item, { title: "GitHub account", actions:
                h(ActionPanel, null, h(Action, { title: "Show Details", onAction: () => push(h(Details)) })) }));
            };
            """
        await runtime.start(
            session: "navigation", code: command, file: URL(fileURLWithPath: "/tmp/navigation.js"),
            mode: .view, context: launchContext())
        await settle()
        guard let parent = recorder.trees.last,
            let item = RaycastExtensionScreen(tree: parent, query: "github").items.first,
            let handler = RaycastExtensionScreen.actions(in: item.node.node("actions")).first?.handler
        else {
            check("navigation fixture renders searchable parent", false)
            return
        }
        let original = RaycastExtensionSearchState.Screen(query: "github", selection: 0)
        var search = RaycastExtensionSearchState()
        await runtime.dispatch(session: "navigation", handler: handler, payload: "[]")
        await settle()
        guard let details = recorder.trees.last,
            let pushed = search.navigate(to: details.depth, current: original)
        else {
            check("navigation fixture pushes a list", false)
            return
        }
        check(
            "old query reproduces hidden details",
            RaycastExtensionScreen(tree: details, query: original.query).items.isEmpty)
        check(
            "push exposes all detail rows",
            RaycastExtensionScreen(tree: details, query: pushed.query).items.count == 2)
        check("runtime pops detail list", await runtime.popNavigation(session: "navigation"))
        await settle()
        let restored = recorder.trees.last.flatMap {
            search.navigate(to: $0.depth, current: pushed)
        }
        check("runtime pop restores original search", restored == original)
        check(
            "navigation reports no runtime failures", recorder.failures.isEmpty,
            recorder.failures.joined(separator: "\n"))
        check("navigation needs no external calls", host.calls.isEmpty)
        await runtime.stop(session: "navigation")
    }

    /// Drives a dropdown-filtered command from its empty first render to visible results.
    @MainActor
    @Test static func searchAccessoryRuntimeChecks() async {
        let (runtime, _, recorder) = makeRuntime()
        do {
            try await runtime.boot(
                config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        } catch {
            check("search accessory runtime boots", false, error.localizedDescription)
            return
        }

        let command = """
            "use strict";
            const { List } = require("@raycast/api");
            const React = require("react");
            const h = React.createElement;
            module.exports.default = function Command() {
              const [type, setType] = React.useState(null);
              const accessory = h(List.Dropdown, {
                defaultValue: "all",
                onChange: setType,
              },
                h(List.Dropdown.Item, { title: "All Types", value: "all" }),
                h(List.Dropdown.Item, { title: "Folders", value: "folders" })
              );
              return h(List, { searchBarAccessory: accessory },
                type ? h(List.Item, { title: "filter=" + type }) : null
              );
            };
            """
        await runtime.start(
            session: "sAccessory", code: command,
            file: URL(fileURLWithPath: "/tmp/search-accessory.js"), mode: .view,
            context: launchContext())
        await settle()

        guard let firstTree = recorder.trees.last else {
            check("dropdown-filtered command renders", false)
            runtime.shutdown()
            return
        }
        let firstScreen = RaycastExtensionScreen(tree: firstTree, query: "")
        check("dropdown-filtered command starts empty", firstScreen.items.isEmpty)
        guard
            let accessory = RaycastExtensionSearchAccessory(
                node: firstTree.activeRoot?.node("searchBarAccessory")),
            let initialValue = accessory.initialValue(stored: nil),
            let handler = accessory.onChange
        else {
            check("live dropdown exposes an initial dispatch", false)
            runtime.shutdown()
            return
        }
        check("live dropdown exposes an initial dispatch", initialValue == "all")
        check("an uncontrolled dropdown leaves the value to Swift", accessory.controlledValue == nil)

        await runtime.dispatch(
            session: "sAccessory", handler: handler,
            payload: RaycastExtensionRuntime.jsonString(from: [initialValue]))
        await settle()
        let seededScreen = recorder.trees.last.map { RaycastExtensionScreen(tree: $0, query: "") }
        check(
            "initial dropdown dispatch reveals filtered rows",
            seededScreen?.items.first?.node.string("title") == "filter=all",
            seededScreen?.items.first?.node.string("title") ?? "no row")

        let renderCount = recorder.trees.count
        await settle(50)
        check(
            "a seeded dropdown settles rather than re-rendering",
            recorder.trees.count == renderCount,
            "\(renderCount) → \(recorder.trees.count)")

        // The node id is what the held pick is keyed by, so a re-render must not renumber it.
        check(
            "the dropdown keeps its node id across renders",
            recorder.trees.last.flatMap {
                RaycastExtensionSearchAccessory(node: $0.activeRoot?.node("searchBarAccessory"))?.nodeID
            } == accessory.nodeID)
        await runtime.stop(session: "sAccessory")
    }

    @MainActor
    @Test static func formStoreValueRuntimeChecks() async {
        func field(_ id: String, in tree: RaycastRenderTree?) -> RaycastRenderNode? {
            tree?.activeRoot?.children.first { $0.string("id") == id }
        }

        let (first, host, recorder) = makeRuntime()
        try? await first.boot(config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        await first.start(
            session: "sStore", code: storeValueCommand, file: URL(fileURLWithPath: "/tmp/store.js"),
            mode: .view, context: launchContext(command: "generate"))
        await settle(until: { field("format", in: recorder.trees.last) != nil })
        check(
            "a storeValue field without a saved value starts empty",
            field("format", in: recorder.trees.last)?.string("value") == "")

        for (id, value) in [("format", "{word}-{number:4}" as Any), ("scratch", "typed"), ("remember", true)]
        {
            guard let handler = field(id, in: recorder.trees.last)?.handler("onBellpullChange") else {
                check("form field \(id) exposes a change handler", false)
                return
            }
            await first.dispatch(
                session: "sStore", handler: handler, payload: RaycastExtensionRuntime.jsonString(from: [value]))
        }
        await settle()
        check("editing a form stores nothing", host.storedForms.isEmpty)

        guard
            let submit = recorder.trees.last?.activeRoot?.firstDescendant(ofType: "Action")?.handler(
                "onAction")
        else {
            check("the form exposes its submit action", false)
            return
        }
        await first.dispatch(session: "sStore", handler: submit, payload: "[]")
        await settle(until: { !host.storedForms.isEmpty })
        let stored = host.storedForms.last
        check("submitting stores under the running command", stored?.command == "generate")
        check(
            "submitting stores only the storeValue fields",
            stored?.values == ["format": #""{word}-{number:4}""#, "remember": "true"],
            String(describing: stored?.values))
        await first.stop(session: "sStore")
        first.shutdown()

        let (second, secondHost, secondRecorder) = makeRuntime()
        try? await second.boot(config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        await second.start(
            session: "sRestore", code: storeValueCommand, file: URL(fileURLWithPath: "/tmp/store.js"),
            mode: .view,
            context: launchContext(
                command: "generate",
                formValues: (stored?.values ?? [:]).merging(["scratch": #""leaked""#]) { $1 }))
        await settle(until: { field("format", in: secondRecorder.trees.last) != nil })
        let tree = secondRecorder.trees.last
        check(
            "a fresh runtime restores the submitted text",
            field("format", in: tree)?.string("value") == "{word}-{number:4}",
            field("format", in: tree)?.string("value") ?? "nil")
        check("a fresh runtime restores the checkbox", field("remember", in: tree)?.bool("value") == true)
        check(
            "a field without storeValue ignores a saved value",
            field("scratch", in: tree)?.string("value") == "blank")

        if let submit = tree?.activeRoot?.firstDescendant(ofType: "Action")?.handler("onAction") {
            await second.dispatch(session: "sRestore", handler: submit, payload: "[]")
            await settle(until: { !secondHost.toasts.isEmpty })
        }
        check(
            "a restored value reaches onSubmit",
            secondHost.toasts == ["{word}-{number:4}|blank|true"],
            secondHost.toasts.joined(separator: ","))
        await second.stop(session: "sRestore")
        second.shutdown()
    }

    @MainActor
    @Test static func menuBarRuntimeChecks() async {
        for (value, expected) in [("10m", 600.0), ("1h", 3600), ("1d", 86400), ("30s", 30), ("1s", 10)] {
            check("interval \(value)", RaycastExtensionRefreshPolicy.parse(value, floor: 10) == expected)
        }
        for value in ["", "0m", "-1m", "NaNm", "Infinityh", "1e308d", "5x"] {
            check("reject interval \(value)", RaycastExtensionRefreshPolicy.parse(value, floor: 10) == nil)
        }
        let (runtime, _, recorder) = makeRuntime()
        defer { runtime.shutdown() }
        try? await runtime.boot(config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        var context = launchContext(mode: .menuBar)
        context.launchType = .background
        context.launchContext = ["source": .string("fixture")]
        let code = #"""
            const React = require("react");
            const { MenuBarExtra, environment } = require("@raycast/api");
            module.exports.default = function(props) {
              const [title, setTitle] = React.useState(props.launchType + "|" + environment.launchType);
              return React.createElement(MenuBarExtra, { title, tooltip: props.launchContext.source },
                React.createElement(MenuBarExtra.Item, { title: "Refresh", onAction: async (event) => {
                  await new Promise(resolve => setTimeout(resolve, 40));
                  setTitle(event.type);
                }, alternate: React.createElement(MenuBarExtra.Item, { title: "Alternate", onAction() {} }) }));
            };
            """#
        await runtime.start(
            session: "bar", code: code, file: URL(fileURLWithPath: "/tmp/menu.js"),
            mode: .menuBar, context: context)
        await settle()
        let root = recorder.trees.last?.activeRoot
        check("menu-bar renders in JavaScriptCore", root?.type == "MenuBarExtra", recorder.failures.joined())
        check(
            "background launch reaches props and environment",
            root?.string("title") == "background|background")
        check("launch context reaches props", root?.string("tooltip") == "fixture")
        check(
            "alternate survives serialization",
            root?.children.first?.node("alternate")?.handler("onAction") != nil)
        if let handler = root?.children.first?.handler("onAction") {
            await runtime.dispatch(
                session: "bar", handler: handler, payload: #"[{"type":"right-click"}]"#,
                completesSession: true)
            check("menu action does not finish before its promise", !recorder.finished)
            await settle()
            check("menu action finishes after its promise", recorder.finished)
            check(
                "menu action forwards event",
                recorder.trees.last?.activeRoot?.string("title") == "right-click")
        }
        await runtime.stop(session: "bar")
    }

    /// `withAccessToken` hands React an async component, which only renders while the promise it
    /// suspended on comes back rather than being remade every attempt (#519).
    @MainActor
    @Test static func asyncComponentChecks() async {
        let (runtime, _, recorder) = makeRuntime()
        do {
            try await runtime.boot(
                config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        } catch {
            check("async component runtime boots", false, error.localizedDescription)
            return
        }

        let command = """
            "use strict";
            const { List, ActionPanel, Action } = require("@raycast/api");
            const React = require("react");
            const h = React.createElement;
            function Inner() {
              const [count, setCount] = React.useState(0);
              return h(List, null, h(List.Item, {
                title: "count=" + count,
                actions: h(ActionPanel, null,
                  h(Action, { title: "Bump", onAction: () => setCount((v) => v + 1) })),
              }));
            }
            async function Wrapped(props) { return await Inner(props); }
            module.exports.default = function Command(props) { return h(Wrapped, props); };
            """
        await runtime.start(
            session: "sAsync", code: command, file: URL(fileURLWithPath: "/tmp/async.js"),
            mode: .view, context: launchContext())
        await settle()

        check(
            "an async command renders", recorder.failures.isEmpty,
            recorder.failures.joined(separator: "\n"))
        guard let tree = recorder.trees.last else {
            check("an async command reaches the screen", false)
            runtime.shutdown()
            return
        }
        var screen = RaycastExtensionScreen(tree: tree, query: "")
        check(
            "an async command reaches the screen",
            screen.items.first?.node.string("title") == "count=0",
            screen.items.first?.node.string("title") ?? "nil")

        let actions = RaycastExtensionScreen.actions(in: screen.actionPanel(forItemAt: 0))
        if let handler = actions.first?.handler {
            await runtime.dispatch(
                session: "sAsync", handler: handler,
                payload: RaycastExtensionRuntime.jsonString(from: []))
            await settle()
            screen = RaycastExtensionScreen(tree: recorder.trees.last!, query: "")
            check(
                "state inside an async command still updates",
                screen.items.first?.node.string("title") == "count=1",
                screen.items.first?.node.string("title") ?? "nil")
        } else {
            check("state inside an async command still updates", false, "no dispatchable action")
        }
        await runtime.stop(session: "sAsync")
    }

    /// The accessory label rule lives in the view layer; mirror just the string case for the harness.
    static func accessoryLabel(_ value: RaycastRenderValue?) -> String? {
        guard let value else { return nil }
        if let text = value.stringValue { return text }
        return value.objectValue?["text"]?.stringValue
    }
}

extension RaycastRenderNode {
    func firstDescendant(ofType type: String) -> RaycastRenderNode? {
        if self.type == type { return self }
        for child in children + props.values.compactMap(\.nodeValue) {
            if let hit = child.firstDescendant(ofType: type) { return hit }
        }
        return nil
    }
}
