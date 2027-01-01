import AppKit

/// What ⇧⌘A offers to attach, in the palette's own menu for Quick AI and a native one for the window.
@MainActor
enum ChatAttachMenu {
    static let id = "attach"
    static let screenshotSymbol = "camera.viewfinder"
    static var safariTitle: String { String(localized: "Current Safari Page") }
    static var screenshotTitle: String { String(localized: "Screenshot…") }
    private static var filesTitle: String { String(localized: "Attach Files…") }

    static func item(coordinator: QuickAICoordinator) -> PopoverMenuItem {
        let sources = coordinator.contentSources.map { source in
            PopoverMenuItem(title: source.title, systemImage: source.symbol) {
                coordinator.attachContent(from: source)
            }
        }
        let items =
            [
                PopoverMenuItem(title: safariTitle, systemImage: "safari") { coordinator.attachSafariPage() },
                PopoverMenuItem(title: filesTitle, systemImage: "paperclip") { coordinator.chooseFiles() }
            ] + sources + [
                PopoverMenuItem(title: screenshotTitle, systemImage: screenshotSymbol) {
                    coordinator.attachScreenshot()
                }
            ]
        return PopoverMenuItem(
            title: String(localized: "Attach"), icon: .symbol("paperclip"), shortcut: "⇧⌘A",
            submenu: .init(
                id: id, content: PopoverMenuContent(header: String(localized: "Attach"), items: items)))
    }

    static func menu(chat: AIChatState, coordinator: AIChatCoordinator) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(
            ClosureMenuItem(safariTitle, symbol: "safari") {
                Task { await coordinator.attachSafariPage(to: chat) }
            })
        menu.addItem(
            ClosureMenuItem(filesTitle, symbol: "paperclip") { coordinator.chooseFiles(for: chat) })
        for source in coordinator.contentSources {
            menu.addItem(
                ClosureMenuItem(source.title, symbol: source.symbol) {
                    coordinator.attachContent(from: source, to: chat)
                })
        }
        menu.addItem(
            ClosureMenuItem(screenshotTitle, symbol: screenshotSymbol) {
                coordinator.attachScreenshot(to: chat)
            })
        return menu
    }
}
