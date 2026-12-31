import SwiftUI

struct ScreenshotsSettingsView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        return Form {
            Section {
                Toggle(isOn: $settings.screenshotsEnabled) {
                    SettingsFeatureToggleLabel(
                        anchor: .screenshotsScreenshots, title: "Enable Screenshot Search",
                        subtitle: "Finds images by the text in them. Recognized on this Mac while idle.")
                }
            }
            .settingsAnchor(.screenshotsScreenshots)

            Section {
                Picker(selection: $settings.screenshotDefaultAction) {
                    ForEach(ScreenshotDefaultAction.allCases) { action in
                        Text(action.title).tag(action)
                    }
                } label: {
                    SettingsRowTitle(.screenshotsScreenshots, "Default action")
                    Text("↵ does this, and Paste takes its shortcut.")
                }
            }
            .settingsEnabled(settings.screenshotsEnabled)
            FeatureCommandsSection(owner: .screenshots, anchor: .screenshotsCommands)
                .settingsEnabled(settings.screenshotsEnabled)
            ScreenshotFoldersSection()
                .settingsEnabled(settings.screenshotsEnabled)
        }
        .formStyle(.grouped)
        .settingsScrollTarget(.screenshots)
    }

    /// Empty while the feature is off: folders arrive by sync before this Mac agreed to open them.
    static func problems(in settings: AppSettings, homeDirectory: URL) -> [String: ScreenshotFolderProblem] {
        guard settings.screenshotsEnabled else { return [:] }
        return settings.screenshotFolders.reduce(into: [:]) { problems, folder in
            guard let url = ScreenshotFolderSetting.url(for: folder, homeDirectory: homeDirectory) else {
                problems[folder] = .missing
                return
            }
            problems[folder] = ScreenshotScanner.problem(with: url)
        }
    }
}

struct ScreenshotFoldersSection: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppSettings.self) private var settings
    /// Recomputed only on change: opening every folder is too much per body render.
    @State private var problems: [String: ScreenshotFolderProblem] = [:]

    private let home = FileManager.default.homeDirectoryForCurrentUser

    var body: some View {
        Section {
            ForEach(settings.screenshotFolders, id: \.self) { folder in
                SettingsScopeRow(
                    scope: folder,
                    path: ScreenshotFolderSetting.url(for: folder, homeDirectory: home)?.path ?? folder,
                    isMissing: problems[folder] != nil,
                    problem: problems[folder] == .unreadable
                        ? "Bellpull can’t read this folder. Check its permissions."
                        : "This location no longer exists.",
                    readsIcon: settings.screenshotsEnabled
                ) {
                    settings.screenshotFolders.removeAll { $0 == folder }
                }
            }

            Button("Add…", action: addFolders)
                .help("Add a folder of screenshots.")
        } header: {
            SettingsSectionHeader(.screenshotsFolders)
        } footer: {
            Text("Includes subfolders. Images that are only in the cloud are not listed.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onAppear(perform: refreshProblems)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshProblems() }
        }
        .onChange(of: settings.screenshotFolders) { _, _ in refreshProblems() }
        .onChange(of: settings.screenshotsEnabled) { _, _ in refreshProblems() }
    }

    private func refreshProblems() {
        problems = ScreenshotsSettingsView.problems(in: settings, homeDirectory: home)
    }

    private func addFolders() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Add")
        panel.message = String(localized: "Choose the folders your screenshots are kept in.")
        // Bellpull is an accessory app, so the panel opens behind the frontmost app without this.
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        settings.screenshotFolders = ScreenshotFolderSetting.normalize(
            settings.screenshotFolders + panel.urls.map(\.path), homeDirectory: home)
    }
}
