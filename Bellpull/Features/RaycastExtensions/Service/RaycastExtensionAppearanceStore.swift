import Foundation

/// Keyed by manifest name like preferences, so a reinstall keeps the choice.
@MainActor
@Observable
final class RaycastExtensionAppearanceStore {
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key = "raycastExtensionAppearances"

    private(set) var overrides: [String: RaycastExtensionAppearance]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
            let decoded = try? JSONDecoder().decode([String: RaycastExtensionAppearance].self, from: data)
        {
            overrides = decoded
        } else {
            overrides = [:]
        }
    }

    func appearance(for extensionName: String) -> RaycastExtensionAppearance? {
        overrides[extensionName]
    }

    /// `nil` restores the extension's own icon.
    func set(_ appearance: RaycastExtensionAppearance?, for extensionName: String) {
        if let appearance {
            overrides[extensionName] = appearance
        } else {
            overrides.removeValue(forKey: extensionName)
        }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(overrides) else { return }
        defaults.set(data, forKey: key)
    }
}
