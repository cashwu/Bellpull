import Foundation

enum RaycastExtensionLaunchError: LocalizedError {
    case unknownCommand(String)
    case unsupported(String)
    case turnedOff
    case notBuilt(String)
    case missingPreferences([RaycastExtensionPreferenceSchema])

    var errorDescription: String? {
        switch self {
        case .unknownCommand(let id):
            return String(localized: "No installed Raycast extension provides “\(id)”")
        case .unsupported(let reason): return reason
        case .turnedOff: return String(localized: "Raycast extensions are turned off.")
        case .notBuilt(let name):
            return String(localized: "\(name) has no built bundle — reinstall the extension.")
        case .missingPreferences(let schemas):
            let names = schemas.map(\.displayTitle).joined(separator: ", ")
            return String(localized: "This command needs its preferences set first: \(names).")
        }
    }
}
