import Foundation
import Observation

enum EditorSaveState: Equatable {
    case idle
    case saving
    case failed(String)

    var errorMessage: String? {
        guard case .failed(let message) = self else { return nil }
        return message
    }
}

/// One opened palette form: what is typed into it, and whether that is worth keeping.
@MainActor
protocol EditorSession: AnyObject {
    var form: PaletteMode { get }
    /// The saved item being edited; nil for a new one.
    var itemID: String? { get }
    var draftName: String { get }
    /// Whether the fields differ from how the form opened.
    var isModified: Bool { get }
    var saveState: EditorSaveState { get }
}

extension EditorSession {
    /// A failed save counts even with nothing changed, as a form filled by a link can fail too.
    var isDraft: Bool {
        switch saveState {
        case .idle: isModified
        case .saving: false
        case .failed: true
        }
    }
}
