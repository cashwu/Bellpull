import BellpullKit
import SwiftUI

struct ImageModificationSettings: View {
    @Environment(AppCore.self) private var core
    @Environment(RaycastExtensionLibrary.self) private var library
    @State private var confirming = false
    @State private var failed = false
    private static let owner = RaycastBundledExtensions.app.imageModification

    var body: some View {
        Section {
            if core.nativeExtensions.imageGrant == nil {
                Button("Approve Image Modification…") { confirming = true }
            } else {
                Button("Revoke Image Modification", role: .destructive) { change(false) }
            }
            if let owner = Self.owner { NativeCommandSettings(owner: owner) }
            DisclosureGroup("Image Preferences") {
                Picker("Image Source", selection: selection("inputMethod", "Finder")) {
                    Text(verbatim: "Finder").tag("Finder")
                    Text("Clipboard").tag("Clipboard")
                }
                Picker("Image Output", selection: selection("imageResultHandling", "saveInContainingFolder")) {
                    Text("Save in Same Folder").tag("saveInContainingFolder")
                    Text("Replace with Backup").tag("replaceOriginal")
                    Text("Copy to Clipboard").tag("copyToClipboard")
                    Text("Open in Preview").tag("openInPreview")
                    Text("Save to Downloads").tag("saveToDownloads")
                    Text("Save to Desktop").tag("saveToDesktop")
                }
                Picker("Rotation Unit", selection: selection("rotationUnit", "degrees")) {
                    Text("Degrees").tag("degrees")
                    Text("Radians").tag("radians")
                }
                Toggle("Prefer Lossless Conversion", isOn: flag("useLosslessConversion", false))
                Toggle("Filter Previews", isOn: flag("showPreviews"))
                Toggle("Pattern Previews", isOn: flag("generatePreviews"))
                TextField("Hidden Filters", text: selection("hiddenFilters", ""))
                TextField("Padding Color", text: selection("defaultPadColor", "#FFFFFF"))
                TextField("Background Color", text: selection("defaultBgColor", ""))
                Toggle("Crop to Subject", isOn: flag("cropByDefault"))
                Toggle("Preserve Image Format", isOn: flag("preserveFormat"))
                DisclosureGroup("Conversion Formats") {
                    Picker("JPEG Extension", selection: selection("jpegExtension", "jpeg")) {
                        Text(verbatim: "jpeg").tag("jpeg")
                        Text(verbatim: "jpg").tag("jpg")
                    }
                    ForEach(ImageEncoder.formats, id: \.self) { format in
                        Toggle(isOn: flag("show" + format.uppercased())) { Text(verbatim: format.uppercased()) }
                    }
                }
            }
        } header: { Text("Image Modification") }
        .confirmationDialog("Allow image commands?", isPresented: $confirming) {
            Button("Approve Image Modification") { change(true) }
        } message: {
            Text("Commands can read Finder selections or the clipboard, write images, and run local image tools. Replacing files requires confirmation.")
        }
        .alert("Couldn’t save image approval", isPresented: $failed) { Button("OK") {} }
    }

    private func selection(_ key: String, _ fallback: String) -> Binding<String> {
        Binding(get: { library.preference(extension: "sips", key: key)?.stringValue ?? fallback },
                set: { library.setPreference(extension: "sips", key: key, value: .string($0)) })
    }

    private func flag(_ key: String, _ fallback: Bool = true) -> Binding<Bool> {
        Binding(get: { library.preference(extension: "sips", key: key)?.boolValue ?? fallback },
                set: { library.setPreference(extension: "sips", key: key, value: .bool($0)) })
    }

    private func change(_ approved: Bool) {
        do { try core.nativeExtensions.approveImage(approved) }
        catch { failed = true }
    }
}
