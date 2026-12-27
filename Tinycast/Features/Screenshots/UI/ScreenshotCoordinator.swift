import Foundation

@MainActor
final class ScreenshotCoordinator {
    private let settings: AppSettings
    private let library: ScreenshotLibrary

    init(settings: AppSettings, library: ScreenshotLibrary) {
        self.settings = settings
        self.library = library
    }

    /// Reads and recognizes the chosen folders, or drops the recognized text while the feature is off.
    func applySettings() {
        guard settings.screenshotsEnabled else { return library.apply(folders: nil) }
        let home = FileManager.default.homeDirectoryForCurrentUser
        library.apply(
            folders: ScreenshotFolderSetting.normalize(settings.screenshotFolders, homeDirectory: home)
                .compactMap { ScreenshotFolderSetting.url(for: $0, homeDirectory: home) })
    }
}
