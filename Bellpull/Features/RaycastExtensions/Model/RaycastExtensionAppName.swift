import Foundation

extension Bundle {
    /// The name a bundle declares for itself, which is what `getApplications()` reports in Raycast.
    var declaredAppName: String {
        AppDisplayName.named(object(forInfoDictionaryKey: "CFBundleDisplayName"))
            ?? AppDisplayName.named(object(forInfoDictionaryKey: "CFBundleName"))
            ?? bundleURL.deletingPathExtension().lastPathComponent
    }
}
