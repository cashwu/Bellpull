import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Tinycast

extension RaycastExtensionTests {
    @MainActor
    @Test static func nodeContractChecks() async {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tinycast-archive-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (runtime, host, recorder) = makeRuntime()
        try? await runtime.boot(config: .current(supportDirectory: directory))
        let command = """
            const fs = require("fs"), zlib = require("zlib"), assert = require("assert");
            const call = (name, ...args) => new Promise((resolve, reject) =>
              fs[name](...args, (error, ...values) => error ? reject(error) : resolve(values)));
            module.exports.default = async () => {
              const file = "\(directory.path)/output", moved = file + ".moved";
              const gzip = Buffer.from("H4sIAAAAAAAC/ytJLGL4X5BYmZOfmAIANNN0xgwAAAA=", "base64");
              const expected = Buffer.from("74617200ff7061796c6f6164", "hex");
              const unzip = new zlib.Unzip();
              const concat = Buffer.concat;
              let decoded;
              try {
                Buffer.concat = (chunks) => chunks;
                assert.equal(unzip._processChunk(gzip.subarray(0, 10), 0).length, 0);
                decoded = unzip._processChunk(gzip.subarray(10), 4);
              } finally { Buffer.concat = concat; unzip.close(); }
              assert(decoded.equals(expected));
              const flags = fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_EXCL;
              const [fd] = await call("open", file, flags, 0o600);
              const [written, same] = await call("write", fd, decoded, 0, decoded.length, null);
              assert.equal(written, expected.length); assert(same === decoded);
              await call("futimes", fd, new Date(1000000), new Date(2000000));
              await call("close", fd);
              const code = (fn) => { try { fn(); return "none"; } catch (error) { return error.code; } };
              assert.equal(code(() => fs.openSync(file, "wx")), "EEXIST");
              const [reader] = await call("open", file, "r");
              fs.renameSync(file, moved);
              const buffer = Buffer.alloc(expected.length + 2, 42);
              const [count, sameBuffer] = await call("read", reader, buffer, 1, expected.length, 0);
              assert.equal(count, expected.length); assert(sameBuffer === buffer);
              assert(buffer.subarray(1, -1).equals(expected)); assert.equal(buffer[0], 42);
              assert.equal(fs.readSync(reader, buffer, 0, 3, null), 3);
              assert.equal(buffer.subarray(0, 3).toString(), "tar");
              assert.equal(fs.readSync(reader, buffer, 0, expected.length, null), expected.length - 3);
              assert.equal(fs.readSync(reader, buffer, 0, 1, null), 0);
              fs.closeSync(reader);
              assert.equal(code(() => fs.readSync(reader, buffer, 0, 1, null)), "EBADF");
              assert.equal(code(() => fs.openSync(moved + "/nested", "w")), "ENOTDIR");
              const writer = fs.openSync(moved, "r+");
              fs.writeSync(writer, Buffer.from("X"), 0, 1, 2);
              fs.writeSync(writer, Buffer.from("Y"), 0, 1, null);
              fs.closeSync(writer);
              assert.equal(fs.readFileSync(moved).subarray(0, 3).toString(), "YaX");
              const listing = "\(directory.path)/listing";
              fs.mkdirSync(listing + "/folder", { recursive: true });
              assert.equal(code(() => fs.mkdirSync(listing + "/folder")), "EEXIST");
              assert.equal(code(() => fs.mkdirSync(moved)), "EEXIST");
              assert.equal(code(() => fs.mkdirSync(listing + "/missing/child")), "ENOENT");
              assert.equal(await call("mkdir", listing + "/folder").then(
                () => "none", (error) => error.code), "EEXIST");
              fs.mkdirSync(listing + "/folder", { recursive: true });
              fs.utimesSync(listing, new Date(1000000), new Date(2000005));
              const stamped = fs.statSync(listing);
              assert.equal(stamped.atime.getTime(), 1000000);
              assert.equal(stamped.mtime.getTime(), 2000005);
              assert.equal(stamped.mode & 0o170000, 0o040000);
              await call("utimes", listing, 3000, 4000.25);
              assert.equal(fs.statSync(listing).mtime.getTime(), 4000250);
              await fs.promises.utimes(listing, "5000", "6000.125");
              assert.equal(fs.statSync(listing).mtime.getTime(), 6000125);
              for (const stamp of [1700000000001, 1700000000999, Date.now()]) {
                await call("utimes", listing, new Date(stamp), new Date(stamp));
                assert.equal(fs.statSync(listing).mtime.getTime(), stamp);
              }
              const touched = Date.now();
              fs.utimesSync(listing, -1, -1);
              assert(fs.statSync(listing).mtimeMs >= touched);
              assert(fs.statSync(listing).mtimeMs <= Date.now());
              assert.equal(code(() => fs.utimesSync(listing + "/missing", 0, 0)), "ENOENT");
              assert.equal(code(() => fs.utimesSync(listing, Infinity, 0)), "ERR_INVALID_ARG_VALUE");
              fs.writeFileSync(listing + "/entry", "");
              const handle = fs.opendirSync(listing);
              assert.equal(handle.path, listing);
              const first = handle.readSync(), second = handle.readSync();
              assert.equal(handle.readSync(), null);
              handle.closeSync();
              assert.equal(code(() => handle.readSync()), "ERR_DIR_CLOSED");
              const byName = Object.fromEntries([first, second].map((entry) => [entry.name, entry]));
              assert(byName.entry.isFile() && byName.folder.isDirectory());
              assert.equal(byName.entry.parentPath, listing);
              const [callbackDir] = await call("opendir", listing);
              assert.equal((await callbackDir.read()).constructor, fs.Dirent);
              await callbackDir.close();
              const iterated = await Array.fromAsync(await fs.promises.opendir(listing));
              assert.equal(iterated.map((entry) => entry.name).sort().join(), "entry,folder");
              const zlibDecoded = new zlib.Unzip()._processChunk(
                Buffer.from("eJwrSSxi+F+QWJmTn5gCACHpBTE=", "base64"), 4);
              assert(zlibDecoded.equals(expected));
              const invalid = new zlib.Unzip();
              assert.throws(() => invalid._processChunk(Buffer.from("invalid"), 4));
              invalid.close();
              // axios picks its Node http adapter by this tag, and inherits from streams ES5-style.
              assert.equal(Object.prototype.toString.call(process), "[object process]");
              const { Readable, Writable } = require("stream");
              // node-fetch sends a body through `Readable.from`, which never splits it into bytes.
              const body = await Array.fromAsync(Readable.from("hello"));
              assert.equal(body.length, 1); assert.equal(String(body[0]), "hello");
              function Legacy() { Writable.call(this, { highWaterMark: 7 }); }
              Legacy.prototype = Object.create(Writable.prototype);
              Legacy.prototype._write = function (chunk, encoding, callback) { this.seen = chunk; callback(); };
              const legacy = new Legacy();
              assert(legacy instanceof Writable);
              assert.equal(legacy.writableLength, 0);
              legacy.write(Buffer.from("hi"));
              assert.equal(String(legacy.seen), "hi");
              await require("@raycast/api").showHUD("archive IO passed");
            };
            """
        await runtime.start(
            session: "archive", code: command, file: directory.appendingPathComponent("test.js"),
            mode: .noView, context: launchContext(mode: .noView))
        await settle()
        check(
            "node file, zlib and stream contracts", host.huds == ["archive IO passed"],
            recorder.failures.joined(separator: "|"))
        await runtime.stop(session: "archive")
        runtime.shutdown()
    }

    @MainActor
    @Test static func bufferEventChecks() async {
        for (name, body) in [
            (
                "slow-buffer",
                """
                  const { Buffer } = require("buffer");
                  const SafeBuffer = Buffer.from && Buffer.alloc && Buffer.allocUnsafe && Buffer.allocUnsafeSlow
                    ? Buffer : function (size) { return Buffer(size); };
                  assert.equal(new SafeBuffer(4).length, 4);
                  assert(Object.keys(Buffer).includes("allocUnsafeSlow"));
                  const first = SafeBuffer.allocUnsafeSlow(4), second = SafeBuffer.allocUnsafeSlow(4);
                  first[0] = 91;
                  assert.equal(Array.from(second).join(), "0,0,0,0");
                  assert(first.buffer !== second.buffer);
                  assert(Buffer.isBuffer(Buffer.allocUnsafeSlow(0)));
                  assert.equal(Buffer.allocUnsafeSlow(0).length, 0);
                """
            ),
            (
                "once-receiver",
                """
                  const { EventEmitter } = require("events");
                  const emitter = new EventEmitter(), calls = [];
                  assert(emitter.once("ready", function (...args) {
                    calls.push([this === emitter, ...args, emitter.listenerCount("ready")]);
                    emitter.emit("ready", "recursive");
                  }) === emitter);
                  assert(emitter.emit("ready", "value", 7));
                  assert.equal(JSON.stringify(calls), '[[true,"value",7,0]]');
                  assert(!emitter.emit("ready", "again"));
                  let removedCalls = 0;
                  function removed() { removedCalls++; }
                  emitter.once("removed", removed).removeListener("removed", removed);
                  emitter.emit("removed");
                  assert.equal(removedCalls, 0);
                  const ordinary = [];
                  emitter.on("ordinary", function (value) { ordinary.push([this === emitter, value]); });
                  emitter.emit("ordinary", 1);
                  emitter.emit("ordinary", 2);
                  assert.equal(JSON.stringify(ordinary), "[[true,1],[true,2]]");
                """
            )
        ] {
            let (runtime, host, recorder) = makeRuntime()
            try? await runtime.boot(
                config: .current(supportDirectory: FileManager.default.temporaryDirectory))
            let command = """
                module.exports.default = async () => {
                  const assert = require("assert");
                  \(body)
                  await require("@raycast/api").showHUD("\(name) passed");
                };
                """
            await runtime.start(
                session: name, code: command,
                file: FileManager.default.temporaryDirectory.appendingPathComponent("\(name).js"),
                mode: .noView, context: launchContext(mode: .noView))
            await settle()
            check(name, host.huds == ["\(name) passed"], recorder.failures.joined(separator: "|"))
            await runtime.stop(session: name)
            runtime.shutdown()
        }
    }

    @MainActor
    @Test static func sharedArrayBufferChecks() async {
        let (runtime, host, recorder) = makeRuntime()
        defer { runtime.shutdown() }
        do {
            try await runtime.boot(
                config: .current(supportDirectory: FileManager.default.temporaryDirectory))
            let command = #"""
                const assert = require("assert");
                const lock = new Int32Array(new SharedArrayBuffer(4));
                Atomics.store(lock, 0, 5);
                assert.equal(Atomics.add(lock, 0, "3"), 5);
                assert.equal(Atomics.compareExchange(lock, 0, "8", 0), 8);
                assert.equal(Atomics.load(lock, 0), 0);
                assert.equal(Atomics.wait(lock, 0, 1), "not-equal");
                assert.equal(Atomics.wait(lock, undefined, 4294967296, 0), "timed-out");
                assert.equal(Atomics.wait(lock, 0, 0, -1), "timed-out");
                assert.equal(Atomics.notify(lock, 0), 0);
                const started = Date.now();
                assert.equal(Atomics.wait(lock, 0, 0, 40), "timed-out");
                assert(Date.now() - started >= 40);
                const big = new BigInt64Array(new SharedArrayBuffer(8));
                assert.equal(Atomics.wait(big, 0, "0", 0), "timed-out");
                assert.equal(Atomics.wait(big, 0, 1n), "not-equal");
                for (const operation of [
                  () => Atomics.wait(new Uint32Array(1), 0, 0, 0),
                  () => Atomics.wait(lock, 0, 0n, 0),
                  () => Atomics.wait(lock, 0, 0),
                  () => Atomics.wait(lock, 0, 0, Infinity),
                ]) assert.throws(operation, TypeError);
                assert.throws(() => Atomics.wait(lock, 1, 0, 0), RangeError);
                module.exports.default = async () => {
                  await require("@raycast/api").showHUD("SharedArrayBuffer passed");
                };
                """#
            await runtime.start(
                session: "shared-buffer", code: command,
                file: URL(fileURLWithPath: "/tmp/shared-buffer.js"), mode: .noView,
                context: launchContext(mode: .noView))
            await settle(until: { recorder.finished || !recorder.failures.isEmpty })
            check(
                "SharedArrayBuffer allocation and finite waits work in JavaScriptCore",
                host.huds == ["SharedArrayBuffer passed"] && recorder.finished,
                recorder.failures.joined(separator: "|"))
            await runtime.stop(session: "shared-buffer")
        } catch {
            check("SharedArrayBuffer runtime boots", false, String(describing: error))
        }
    }

    /// sql.js loads through `WebAssembly.instantiate`, whose promise never settled on the JS queue.
    @MainActor
    @Test static func webAssemblyChecks() async {
        let (runtime, host, recorder) = makeRuntime()
        try? await runtime.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        let command = """
            module.exports.default = async () => {
              const add = "AGFzbQEAAAABBwFgAn9/AX8DAgEABwcBA2FkZAAACgkBBwAgACABags=";
              const bytes = Buffer.from(add, "base64");
              const { module, instance } = await WebAssembly.instantiate(bytes);
              const compiled = await WebAssembly.instantiate(await WebAssembly.compile(bytes));
              const invalid = await WebAssembly.instantiate(new Uint8Array([0, 1, 2])).then(
                () => "resolved", (error) => error instanceof WebAssembly.CompileError);
              const sum = instance.exports.add(2, 3) + compiled.exports.add(4, 5);
              const isModule = module instanceof WebAssembly.Module;
              await require("@raycast/api").showHUD(`${isModule} ${sum} ${invalid}`);
            };
            """
        await runtime.start(
            session: "wasm", code: command, file: URL(fileURLWithPath: "/tmp/wasm.js"),
            mode: .noView, context: launchContext(mode: .noView))
        await settle()
        check(
            "WebAssembly promise APIs settle", host.huds == ["true 14 true"],
            "\(host.huds) \(recorder.failures.joined(separator: "|"))")
        await runtime.stop(session: "wasm")
        runtime.shutdown()
    }

    /// Raycast's `swift:` wrapper chmods its bundled helper before spawning it: store zips ship it 644.
    @MainActor
    @Test static func swiftHelperChecks() async {
        let helper = FileManager.default.temporaryDirectory
            .appendingPathComponent("tinycast-helper-\(UUID().uuidString)")
        try? Data("#!/bin/sh\necho '{\"hex\":\"#FF0000\"}'\n".utf8).write(to: helper)
        defer { try? FileManager.default.removeItem(at: helper) }

        let (runtime, _, recorder) = makeRuntime()
        try? await runtime.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        let command = """
            "use strict";
            const { Detail } = require("@raycast/api");
            const React = require("react");
            const { chmod } = require("fs/promises");
            const { spawn } = require("child_process");
            module.exports.default = function Command() {
              const [state, setState] = React.useState("pending");
              React.useEffect(() => {
                (async () => {
                  await chmod("\(helper.path)", "755");
                  const child = spawn("\(helper.path)", ["pick"]);
                  const out = [];
                  child.stdout.on("data", (chunk) => out.push(chunk.toString()));
                  child.on("exit", (code) => setState(code + ":" + JSON.parse(out.join("")).hex));
                })().catch((error) => setState("threw:" + error.message));
              }, []);
              return React.createElement(Detail, { markdown: state });
            };
            """
        await runtime.start(
            session: "sSwift", code: command, file: URL(fileURLWithPath: "/tmp/swift-helper.js"),
            mode: .view, context: launchContext())
        await settle(until: { recorder.trees.last?.activeRoot?.string("markdown") == "0:#FF0000" })

        let mode = (try? FileManager.default.attributesOfItem(atPath: helper.path))
            .flatMap { $0[.posixPermissions] as? NSNumber }
        check("chmod applies the requested mode", mode?.intValue == 0o755, String(describing: mode))
        check(
            "a chmodded helper is spawnable",
            recorder.trees.last?.activeRoot?.string("markdown") == "0:#FF0000",
            recorder.trees.last?.activeRoot?.string("markdown") ?? "no tree")
        await runtime.stop(session: "sSwift")
    }

    /// Timers pauses by storing `exec`'s pid and later `process.kill`ing the shell before it rings.
    @MainActor
    @Test static func processKillChecks() async {
        let marker = FileManager.default.temporaryDirectory
            .appendingPathComponent("tinycast-rang-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: marker) }

        let (runtime, _, recorder) = makeRuntime()
        try? await runtime.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        let command = """
            "use strict";
            const { Detail } = require("@raycast/api");
            const React = require("react");
            const { exec } = require("child_process");
            const process = require("process");
            const code = (run) => { try { run(); return "ok"; } catch (error) { return error.code; } };
            module.exports.default = function Command() {
              const [state, setState] = React.useState("pending");
              React.useEffect(() => {
                const child = exec("sleep 1 >/dev/null 2>&1; touch '\(marker.path)'", (error) => {
                  setState([live, error ? "failed" : "passed", child.kill(), code(() => process.kill(0)),
                    code(() => process.kill(2147483647, 0)), code(() => process.kill(child.pid, "SIGNOPE"))
                  ].join(","));
                });
                const live = child.pid > 0 && process.kill(child.pid, 0) && process.kill(child.pid);
              }, []);
              return React.createElement(Detail, { markdown: state });
            };
            """
        await runtime.start(
            session: "sKill", code: command, file: URL(fileURLWithPath: "/tmp/process-kill.js"),
            mode: .view, context: launchContext())
        await settle(1500)

        check(
            "a killed exec child never runs the rest of its script",
            !FileManager.default.fileExists(atPath: marker.path))
        check(
            "exec returns a live pid and process.kill guards Tinycast itself",
            recorder.trees.last?.activeRoot?.string("markdown")
                == "true,failed,false,EPERM,ESRCH,ERR_UNKNOWN_SIGNAL",
            recorder.trees.last?.activeRoot?.string("markdown") ?? "no tree")
        await runtime.stop(session: "sKill")
    }

    @MainActor
    @Test static func stdioDescriptorChecks() async {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("tinycast-stdio-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }

        let (runtime, _, recorder) = makeRuntime()
        try? await runtime.boot(
            config: .current(supportDirectory: FileManager.default.temporaryDirectory))
        let command = """
            "use strict";
            const { Detail } = require("@raycast/api");
            const React = require("react");
            const fs = require("fs");
            const { spawn, spawnSync } = require("child_process");
            const run = (file, args, stdio) => new Promise((resolve) => {
              const child = spawn(file, args, { stdio });
              let out = "";
              child.stdout.on("data", (chunk) => (out += chunk));
              child.on("close", (code) => resolve(code + ":" + out.trim()));
            });
            module.exports.default = function Command() {
              const [state, setState] = React.useState("pending");
              React.useEffect(() => {
                (async () => {
                  const output = fs.openSync("\(file.path)", "wx");
                  const wrote = await run("/bin/echo", ["hello"], ["ignore", output, "pipe"]);
                  fs.closeSync(output);
                  const input = fs.openSync("\(file.path)", "r");
                  const read = await run("/bin/cat", [], [input, "pipe", "pipe"]);
                  fs.closeSync(input);
                  const syncInput = fs.openSync("\(file.path)", "r");
                  const sync = spawnSync("/bin/cat", [], { stdio: [syncInput, "pipe", "pipe"] });
                  fs.closeSync(syncInput);
                  setState([wrote, read, sync.stdout.toString().trim()].join(","));
                })().catch((error) => setState("threw:" + error.message));
              }, []);
              return React.createElement(Detail, { markdown: state });
            };
            """
        await runtime.start(
            session: "sStdio", code: command, file: URL(fileURLWithPath: "/tmp/stdio-descriptors.js"),
            mode: .view, context: launchContext())
        await settle(until: { recorder.trees.last?.activeRoot?.string("markdown") == "0:,0:hello,hello" })

        check(
            "a stdout descriptor receives the child's output",
            (try? String(contentsOf: file, encoding: .utf8)) == "hello\n")
        check(
            "a stdin descriptor feeds spawn and spawnSync",
            recorder.trees.last?.activeRoot?.string("markdown") == "0:,0:hello,hello",
            recorder.trees.last?.activeRoot?.string("markdown") ?? "no tree")
        await runtime.stop(session: "sStdio")
    }
}
