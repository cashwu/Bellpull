// Compiles the real engine sources against JavaScriptCore; pass a directory to run one.

import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Tinycast

struct RaycastExtensionTests {
    static func expect(
        _ condition: Bool, _ label: String, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(condition, "\(label)", sourceLocation: sourceLocation)
    }

    static func check(
        _ label: String, _ condition: Bool, _ detail: String = "",
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(condition, "\(label) \(detail)", sourceLocation: sourceLocation)
    }

    // MARK: - Harness plumbing

    /// `proc` and `fetch` are the app's real ones; main-actor calls get canned answers.
    @MainActor
    final class StubHost: RaycastExtensionHostAPI {
        var calls: [String] = []
        var toasts: [String] = []
        var huds: [String] = []
        var storedForms: [(command: String, values: [String: String])] = []
        private let fetcher = RaycastExtensionFetcher()
        private let sockets = RaycastExtensionWebSocketBridge()

        func perform(api: String, method: String, arguments: [RaycastRenderValue]) async throws -> String {
            calls.append("\(api).\(method)")
            if api == "proc", method == "wait" {
                return RaycastExtensionRuntime.jsonString(
                    from: try await RaycastExtensionAsyncProcess.wait(arguments.first))
            }
            if api == "proc", method == "read" {
                return RaycastExtensionRuntime.jsonString(from: try await RaycastExtensionAsyncProcess.read(arguments))
            }
            if api == "fetch" {
                return RaycastExtensionRuntime.jsonString(from: try await fetcher.request(arguments.first))
            }
            if api == "websocket" {
                return RaycastExtensionRuntime.jsonString(
                    from: try await sockets.perform(method: method, arguments: arguments))
            }
            if api == "dns" {
                return RaycastExtensionRuntime.jsonString(from: await RaycastExtensionNameResolver.resolve(arguments.first))
            }
            switch "\(api).\(method)" {
            case "feedback.showToast":
                toasts.append(arguments.first?.objectValue?["title"]?.stringValue ?? "")
                return "1"
            case "feedback.showHUD":
                huds.append(arguments.first?.stringValue ?? "")
                return ""
            case "form.store":
                storedForms.append(
                    (
                        arguments.first?.stringValue ?? "",
                        arguments.dropFirst().first?.objectValue?.compactMapValues(\.stringValue) ?? [:]
                    ))
                return ""
            case "storage.get", "clipboard.readText":
                return #""""#
            case "storage.all":
                return "{}"
            case "system.frontmostApplication":
                return
                    #"{"name":"Finder","path":"/System/Library/CoreServices/Finder.app","bundleId":"com.apple.finder"}"#
            case "system.applications":
                return "[]"
            default:
                return ""
            }
        }

        func sessionEnded() {
            sockets.closeAll()
        }
    }

    @MainActor
    final class Recorder: RaycastExtensionRuntimeDelegate {
        var trees: [RaycastRenderTree] = []
        var failures: [String] = []
        var logs: [String] = []
        var finished = false

        func runtime(_ runtime: RaycastExtensionRuntime, session: String, didRender tree: RaycastRenderTree) {
            trees.append(tree)
        }
        func runtime(_ runtime: RaycastExtensionRuntime, session: String, didFail message: String) {
            failures.append(message)
        }
        func runtime(_ runtime: RaycastExtensionRuntime, session: String, navigationDepth: Int) {}
        func runtime(_ runtime: RaycastExtensionRuntime, session: String, didFinish: Void) { finished = true }
        func runtime(_ runtime: RaycastExtensionRuntime, log level: String, message: String) {
            logs.append("[\(level)] \(message)")
        }
    }

    @MainActor
    static func makeRuntime() -> (RaycastExtensionRuntime, StubHost, Recorder) {
        let host = StubHost()
        let recorder = Recorder()
        let runtime = RaycastExtensionRuntime(hostAPI: host)
        runtime.setDelegate(recorder)
        return (runtime, host, recorder)
    }

    static func launchContext(
        extensionName: String = "fixture", command: String = "fixture",
        mode: RaycastExtensionCommandMode = .view, assets: String = "/tmp",
        preferences: [String: RaycastExtensionPreferenceValue] = [:], formValues: [String: String] = [:],
        arguments: [String: String] = [:], isDarkAppearance: Bool = true
    ) -> RaycastExtensionLaunchContext {
        RaycastExtensionLaunchContext(
            extensionName: extensionName, extensionTitle: extensionName, commandName: command,
            commandMode: mode, assetsPath: assets, supportPath: "/tmp",
            preferences: preferences, caches: [:], formValues: formValues, arguments: arguments,
            fallbackText: nil, isDarkAppearance: isDarkAppearance)
    }

    /// Let the JS event loop and the main-actor host hops settle.
    static func settle(_ milliseconds: UInt64 = 250) async {
        try? await Task.sleep(nanoseconds: milliseconds * 1_000_000)
    }

    @MainActor
    static func settle(until condition: () -> Bool) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while !condition(), clock.now < deadline {
            do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
        }
    }

    // MARK: - End-to-end through JavaScriptCore

    static let storeValueCommand = """
        "use strict";
        const { Form, ActionPanel, Action, showToast } = require("@raycast/api");
        const React = require("react");
        const h = React.createElement;
        module.exports.default = function Command() {
          return h(Form, {
            actions: h(ActionPanel, null, h(Action.SubmitForm, {
              title: "Generate",
              onSubmit: (values) => showToast({ title: values.format + "|" + values.scratch + "|" + values.remember }),
            })),
          },
            h(Form.TextField, { id: "format", storeValue: true }),
            h(Form.TextField, { id: "scratch", defaultValue: "blank" }),
            h(Form.Checkbox, { id: "remember", label: "Remember", storeValue: true }));
        };
        """
}
