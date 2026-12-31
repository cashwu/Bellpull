import Foundation

struct OpenWithApp: Equatable, Sendable {
    let bundleID: String?
    let name: String
    let url: URL
    /// Its other names, such as the English one of an app shown in another language.
    var alternateTitles: [String] = []

    /// What makes two copies the same app.
    fileprivate var identity: String { bundleID ?? url.path }
}

/// The apps a file can be opened with: the system's suggestions, then every other installed app.
struct OpenWithApps: Equatable, Sendable {
    let suggested: [OpenWithApp]
    let others: [OpenWithApp]

    /// LaunchServices also knows build products and backups, so of several copies one is listed.
    init(preferred: OpenWithApp?, handlers: [OpenWithApp], installed: [OpenWithApp]) {
        let installedCopies = Dictionary(
            installed.map { ($0.identity, $0) }, uniquingKeysWith: { first, _ in first })
        var listed = Set<String>()
        var suggested: [OpenWithApp] = []
        if let preferred {
            listed.insert(preferred.identity)
            suggested.append(preferred)
        }
        for app in handlers where listed.insert(app.identity).inserted {
            suggested.append(installedCopies[app.identity] ?? app)
        }
        self.suggested = suggested
        others = installed.filter { listed.insert($0.identity).inserted }
    }
}
