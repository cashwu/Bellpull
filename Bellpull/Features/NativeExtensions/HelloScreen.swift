#if DEBUG
    import SwiftUI

    struct HelloScreen: PaletteScreen {
        let session: HelloSession
        let executable: URL
        let dark: Bool

        struct Row: Identifiable {
            let id = "hello"
        }

        let rows = [Row()]

        private var title: String {
            let name = String(localized: "Hello World")
            if session.failed { return String(localized: "Couldn’t Run \(name)") }
            return session.text ?? name
        }

        var primaryActionTitle: String {
            if session.failed { return String(localized: "Retry") }
            if session.waiting { return String(localized: "Loading…") }
            return session.actionTitle ?? String(localized: "Run")
        }

        func hasActions(at selection: Int) -> Bool { false }
        func secondary(at selection: Int) -> Bool { false }
        func isPrimaryActionEnabled(at selection: Int) -> Bool { !session.waiting }

        func activate(at selection: Int) {
            session.activate(executable, locale: Bundle.main.preferredLocalizations.first ?? "en", dark: dark)
        }

        func body(selection: Int, scroll: ScrollIntent) -> AnyView {
            AnyView(
                Text(verbatim: title)
                    .font(Theme.Typography.markdownHeading1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(Theme.Spacing.xl))
        }
    }
#endif
