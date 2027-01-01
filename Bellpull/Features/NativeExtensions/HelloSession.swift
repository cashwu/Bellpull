#if DEBUG
    // Adapted from Tinycast v0.23.0 ExtensionSession, © 2026 Abue Ammar, AGPL-3.0.
    import BellpullKit
    import Foundation

    @MainActor @Observable final class HelloSession {
        private typealias Link = ProcessLink<Hello.Message, Hello.Render>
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

        static func executable(path: String?, query: String) -> URL? {
            guard query == "hello world", let path, path.hasPrefix("/") else { return nil }
            return URL(filePath: path)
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
                    fail()
                }
                child.onReceive = { [weak self, weak child] frame in
                    guard let self, let child, link === child else { return }
                    guard frame.type == "render", frame.ui.type == "detail", !frame.ui.isLoading,
                        frame.ui.actions.count == 1
                    else { return fail() }
                    guard frame.revision > (render?.revision ?? 0) else { return }
                    render = frame
                    waiting = false
                }
                child.start()
                child.send(.start(locale: locale, dark: dark, dataFolder: FileManager.default.temporaryDirectory))
            } catch {
                fail()
            }
        }

        private func fail() {
            link?.terminate()
            link = nil
            render = nil
            waiting = false
            failed = true
        }

        func stop() {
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
#endif
