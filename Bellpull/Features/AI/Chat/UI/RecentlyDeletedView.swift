import SwiftUI

/// Recently Deleted, in place of the sidebar's chats: a chat comes back from here or goes for good.
struct RecentlyDeletedView: View {
    let onBack: () -> Void

    @Environment(AIChatCoordinator.self) private var coordinator
    @State private var selection: UUID?
    @FocusState private var focused: Bool

    private var chats: [DeletedChat] { coordinator.history.deletedChats }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.md)
            if chats.isEmpty {
                ContentUnavailableView("No Recently Deleted Chats", systemImage: "trash")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .focusable()
                    .focusEffectDisabled()
                    .focused($focused)
                    .onAppear { focused = true }
            } else {
                list
            }
        }
    }

    private var header: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Button("Back", systemImage: "chevron.backward", action: onBack)
                .labelStyle(.iconOnly)
            Text("Recently Deleted")
                .font(.headline)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button("Delete All Permanently…", systemImage: "trash.slash") {
                Task { await coordinator.eraseAllDeletedChats() }
            }
            .labelStyle(.iconOnly)
            .help("Delete All Permanently…")
            .disabled(chats.isEmpty)
        }
        .buttonStyle(.borderless)
        .frame(height: Theme.Size.aiChatSearchField)
    }

    private var list: some View {
        List(chats, selection: $selection) { chat in
            DeletedChatRow(chat: chat, expiry: chat.expiry(keeping: coordinator.aiSettings.retention)) {
                coordinator.restoreChat(id: chat.id)
            }
        }
        .listStyle(.sidebar)
        // Escape and ⌫ work without a click first.
        .focused($focused)
        .onAppear { focused = true }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let chat = chats.first(where: { ids.contains($0.id) }) {
                Button("Restore Chat", systemImage: "arrow.uturn.backward") {
                    coordinator.restoreChat(id: chat.id)
                }
                Divider()
                Button("Delete Permanently…", systemImage: "trash", role: .destructive) {
                    Task { await coordinator.eraseChat(chat) }
                }
            }
        }
        .onDeleteCommand {
            guard let chat = chats.first(where: { $0.id == selection }) else { return }
            Task { await coordinator.eraseChat(chat) }
        }
    }
}

private struct DeletedChatRow: View {
    let chat: DeletedChat
    let expiry: Date
    let restore: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(chat.conversation.displayTitle)
                    .lineLimit(1)
                    .truncationMode(.tail)
                // Expired chats wait for the next sweep, so the date never reads as past.
                Text("Until \(max(expiry, Date()), format: .dateTime.month().day())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button("Restore Chat", systemImage: "arrow.uturn.backward", action: restore)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Restore Chat")
        }
        .help(chat.conversation.displayTitle)
    }
}
