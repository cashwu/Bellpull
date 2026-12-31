import AppKit
import SwiftUI

struct BackupSettingsView: View {
    @Environment(AppCore.self) private var core
    @Environment(SettingsNavigationState.self) private var navigation
    @Environment(MainAppLink.self) private var mainApp
    @State private var exportSelection = BackupCategory.all
    @State private var importSelection: Set<BackupCategory> = []
    @State private var exporting = false
    @State private var importingBackup = false
    @State private var exportStatus: Status?
    @State private var backupStatus: Status?
    @State private var backupFile: URL?
    @State private var preview: BackupPreview?
    @State private var preparingBackup: Task<Void, Never>?

    private enum Status {
        case success(String)
        case failure(String)
    }

    var body: some View {
        Form {
            if let report = navigation.importReport {
                Section {
                    ImportReportView(report: report) { tab, target in
                        navigation.select(tab, revealing: target)
                    }
                    Button("Done") { navigation.importReport = nil }
                } header: {
                    SettingsSectionHeader(.backupReport)
                }
            }
            FolderSyncSection()

            Section {
                LabeledContent {
                    if exporting {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Export…") { runExport() }.disabled(exportSelection.isEmpty)
                    }
                } label: {
                    SettingsRowTitle(.backupExport, "Export Backup")
                    Text("The ticked items, as one .bellpull file.")
                }
                BackupCategorySelection(selection: $exportSelection)
                if let exportStatus { statusRow(exportStatus) }
            } header: {
                SettingsSectionHeader(.backupExport)
            }

            Section {
                LabeledContent {
                    Button("Choose…") { chooseBackupFile() }
                        .disabled(importingBackup || preparingBackup != nil)
                } label: {
                    SettingsRowTitle(.backupImport, "Backup File")
                    Text(backupFileSubtitle)
                }
                if let manifest = preview?.manifest {
                    BackupCategorySelection(
                        selection: $importSelection, available: available(in: manifest))
                    LabeledContent {
                        if importingBackup {
                            ProgressView().controlSize(.small)
                        } else {
                            Button("Import") { runBackupImport() }
                                .disabled(importSelection.isEmpty)
                        }
                    } label: {
                        Text("Import")
                    }
                }
                if let backupStatus { statusRow(backupStatus) }
            } header: {
                SettingsSectionHeader(.backupImport)
            }
        }
        .formStyle(.grouped)
        .settingsScrollTarget(.backup)
        .onDisappear {
            preparingBackup?.cancel()
            preparingBackup = nil
            if !importingBackup { discardPreview() }
        }
    }

    @ViewBuilder
    private func statusRow(_ status: Status) -> some View {
        switch status {
        case .success(let message):
            Label(message, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failure(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }

    private var backupFileSubtitle: String {
        guard let name = backupFile?.lastPathComponent else {
            return String(localized: "A .bellpull file, or a .tinycast file from an earlier version.")
        }
        if preparingBackup != nil { return name }
        return preview == nil ? String(localized: "\(name) — couldn't be read") : name
    }

    private func available(in manifest: BackupManifest) -> [BackupCategory: Int] {
        Dictionary(
            uniqueKeysWithValues: BackupCategory.ordered(manifest.categories).map {
                ($0, manifest.count($0))
            })
    }

    private func runExport() {
        guard !exporting,
            let destination = BackupActions.chooseSaveLocation(named: "Bellpull", type: .bellpullBackup)
        else { return }
        exporting = true
        exportStatus = nil
        let categories = exportSelection
        Task {
            defer { exporting = false }
            do {
                let report = try await mainApp.runBackup(.export(destination, categories))
                exportStatus = .success(report.message)
            } catch is CancellationError {
            } catch {
                exportStatus = .failure(error.localizedDescription)
            }
        }
    }

    private func chooseBackupFile() {
        guard let url = BackupActions.chooseBackupFile() else { return }
        discardPreview()
        backupFile = url
        backupStatus = nil
        preparingBackup = Task {
            defer { if !Task.isCancelled { preparingBackup = nil } }
            do {
                let prepared = try await mainApp.prepareBackup(at: url)
                preview = prepared
                importSelection = prepared.manifest.categories
            } catch is CancellationError {
            } catch {
                backupStatus = .failure(error.localizedDescription)
            }
        }
    }

    private func runBackupImport() {
        guard let preview, !importingBackup, !importSelection.isEmpty else { return }
        backupStatus = nil
        importingBackup = true
        let categories = importSelection
        Task {
            defer {
                discardPreview()
                backupFile = nil
                importingBackup = false
            }
            if categories.contains(.customCommands) {
                guard
                    await BackupActions.confirmExecutableImport(
                        core: core, commands: preview.customCommands, shortcuts: preview.globalShortcuts)
                else { return }
            }
            do {
                let report = try await mainApp.runBackup(.apply(preview.id, categories))
                navigation.finishedImport(report)
            } catch is CancellationError {
            } catch {
                backupStatus = .failure(error.localizedDescription)
            }
        }
    }

    private func discardPreview() {
        if let preview { mainApp.send(.discardBackup(preview.id)) }
        preview = nil
    }
}

struct ImportReportView: View {
    let report: BackupReport
    let showSettings: (SettingsTab, SettingsTarget?) -> Void

    var body: some View {
        Text(report.message).fixedSize(horizontal: false, vertical: true)
        FeatureSetupReview(features: report.setup, showSettings: showSettings)
        if !report.skipped.isEmpty {
            Text("Skipped").font(.headline)
            ForEach(report.skipped.enumerated(), id: \.offset) { _, item in
                LabeledContent {
                    if let feature = item.destination {
                        Button(feature.title) {
                            let (tab, target) = feature.destination
                            showSettings(tab, target)
                        }
                        .buttonStyle(.link)
                    }
                } label: {
                    Label(item.reason, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
