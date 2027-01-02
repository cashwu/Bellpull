import SwiftUI

struct HelloScreen: PaletteScreen {
    let session: HelloSession
    enum Target {
        #if DEBUG
            case example(URL)
        #endif
        case installed(NativeExtensionStore, NativeExtensionStore.Item)
    }
    let target: Target
    let dark: Bool

    struct Row: Identifiable {
        let id = "hello"
    }

    let rows = [Row()]

    private var title: String {
        let name: String
        switch target {
        #if DEBUG
            case .example: name = String(localized: "Hello World")
        #endif
        case .installed(_, let item):
            guard item.approved else { return String(localized: "Approve in Bellpull Native Extensions settings first.") }
            name = item.command
        }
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
    func isPrimaryActionEnabled(at selection: Int) -> Bool {
        if case .installed(_, let item) = target, !item.approved { return false }
        return !session.waiting
    }

    func activate(at selection: Int) {
        let locale = Bundle.main.preferredLocalizations.first ?? "en"
        switch target {
        #if DEBUG
            case .example(let executable): session.activate(executable, locale: locale, dark: dark)
        #endif
        case .installed(let store, let item):
            session.activate(item, in: store, locale: locale, dark: dark)
        }
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(
            Text(verbatim: title)
                .accessibilityIdentifier(session.pid == nil ? "native.idle" : "native.running")
                .font(Theme.Typography.markdownHeading1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(Theme.Spacing.xl))
    }
}
