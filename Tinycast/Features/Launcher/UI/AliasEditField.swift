import SwiftUI

@MainActor
@Observable
final class AliasEditState {
    let name: String
    var text: String

    init(name: String, text: String) {
        self.name = name
        self.text = text
    }
}

struct AliasEditField: View {
    @Bindable var state: AliasEditState

    var body: some View {
        TextField("", text: $state.text)
            .dialogTextField()
            .accessibilityLabel("Alias for \(state.name)")
            .accessibilityIdentifier("alias.field")
    }
}
