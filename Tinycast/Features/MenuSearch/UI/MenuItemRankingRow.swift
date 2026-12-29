import SwiftUI

/// Settings › Navigation: forgets which menu items were run, in every app.
struct MenuItemRankingRow: View {
    @Environment(AppCore.self) private var core
    @State private var confirmingReset = false

    var body: some View {
        LabeledContent {
            Button("Reset…", role: .destructive) { confirmingReset = true }
                .disabled(core.menuItemRanking.isEmpty)
        } label: {
            SettingsRowTitle(.navigationMenuSearch, "Learned ranking")
            Text("Learned privately from the menu items you run.")
        }
        .confirmationDialog(
            "Reset learned menu item ranking?", isPresented: $confirmingReset, titleVisibility: .visible
        ) {
            Button("Reset Ranking", role: .destructive) { core.menuItemRanking.resetAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Tinycast will relearn the menu items you use in each app.")
        }
    }
}
