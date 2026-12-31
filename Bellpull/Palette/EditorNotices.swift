import SwiftUI

/// What a palette form says about its draft: a change made elsewhere, then the last failed save.
struct EditorNotices: View {
    private let messages: [String]
    @Environment(\.metrics) private var metrics

    init(_ messages: String?...) {
        self.messages = messages.compactMap(\.self)
    }

    var body: some View {
        ForEach(messages, id: \.self) { message in
            Text(message)
                .font(metrics.typography.rowTrailing)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
