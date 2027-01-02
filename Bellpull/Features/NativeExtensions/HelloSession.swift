// Adapted from Tinycast v0.23.0 ExtensionSession, © 2026 Abue Ammar, AGPL-3.0.
import BellpullKit
import Foundation
import os

@MainActor @Observable final class HelloSession {
    private typealias Link = ProcessLink<Hello.Message, Hello.Render>
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Bellpull", category: "NativeSession")
    private let grace: DispatchTimeInterval

    init(grace: DispatchTimeInterval = .milliseconds(500)) {
        self.grace = grace
    }

    private var link: Link?
    @ObservationIgnored private var stopping: [Link] = []
    private var render: Hello.Render?
    private(set) var failed = false
    private(set) var waiting = false
    var text: String? { render?.ui.markdown }
    var actionTitle: String? { render?.ui.actions.first?.title }
    var pid: pid_t? { link?.childProcessIdentifier }

    #if DEBUG
    static func executable(path: String?, query: String) -> URL? {
        guard query == "hello world", let path, path.hasPrefix("/") else { return nil }
        return URL(filePath: path)
    }

    #endif

    @ObservationIgnored private var validation: Task<Void, Never>?

    func activate(_ item: NativeExtensionStore.Item, in store: NativeExtensionStore, locale: String, dark: Bool) {
        guard validation == nil, !waiting, item.approved else { return }
        waiting = true
        failed = false
        validation = Task { [weak self] in
            do {
                let url = try await store.executable(for: item)
                guard let self, !Task.isCancelled else { return }
                validation = nil
                waiting = false
                activate(url, locale: locale, dark: dark)
            } catch {
                guard !Task.isCancelled else { return }
                self?.logger.error("Validation failed: \((error as NSError).code, privacy: .public)")
                self?.fail()
            }
        }
    }

    func activate(_ url: URL, locale: String, dark: Bool) {
        guard !waiting else { return }
        waiting = true
        failed = false
        if let link, let render, let action = render.ui.actions.first {
            link.send(.event(revision: render.revision, action: action.id))
            return
        }
        do {
            let child = try Link.spawn(url, arguments: [], maximum: Hello.maximumFrameBytes, environment: [:])
            link = child
            child.onClose = { [weak self, weak child] _ in
                guard let self, let child, link === child else { return }
                logger.error("Child closed")
                fail()
            }
            child.onReceive = { [weak self, weak child] frame in
                guard let self, let child, link === child else { return }
                guard frame.type == "render", frame.ui.type == "detail", !frame.ui.isLoading,
                    frame.ui.actions.count == 1
                else { return fail() }
                guard frame.revision > (render?.revision ?? 0) else { return }
                render = frame
                if validation == nil { waiting = false }
            }
            child.start()
            child.send(.start(locale: locale, dark: dark, dataFolder: FileManager.default.temporaryDirectory))
        } catch {
            logger.error("Launch failed: \((error as NSError).code, privacy: .public)")
            fail()
        }
    }

    private func fail() {
        validation?.cancel()
        validation = nil
        link?.terminate()
        link = nil
        render = nil
        waiting = false
        failed = true
    }

    func stop() {
        validation?.cancel()
        validation = nil
        waiting = false
        failed = false
        guard let child = link else { return }
        link = nil
        render = nil
        waiting = false
        child.send(.stop)
        stopping.append(child)
        DispatchQueue.main.asyncAfter(deadline: .now() + grace) { [weak self, weak child] in
            guard let child else { return }
            child.terminate()
            self?.stopping.removeAll { $0 === child }
        }
    }

    // The main queue may stop servicing grace timers as soon as the app quits.
    func prepareForTermination() {
        validation?.cancel()
        validation = nil
        link?.terminate()
        link = nil
        render = nil
        waiting = false
        failed = false
        for child in stopping { child.terminate() }
        stopping.removeAll()
    }

    isolated deinit { prepareForTermination() }
}
