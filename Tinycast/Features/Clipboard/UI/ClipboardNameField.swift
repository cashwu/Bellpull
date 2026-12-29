import SwiftUI

@MainActor
@Observable
final class ClipboardNameState {
    var text: String

    init(text: String) {
        self.text = text
    }
}

struct ClipboardNameField: View {
    @Bindable var state: ClipboardNameState

    var body: some View {
        TextField("", text: $state.text)
            .dialogTextField()
            .accessibilityLabel("Name")
            .accessibilityIdentifier("clipboard-name.field")
    }
}
