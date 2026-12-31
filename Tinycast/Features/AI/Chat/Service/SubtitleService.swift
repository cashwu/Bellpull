import AppKit

/// Finder's "Send to Bellpull" on subtitle files. macOS may launch the app for it, so files that come
/// before the app has started wait for it.
@MainActor
final class SubtitleService: NSObject {
    private var waiting: [URL] = []
    private var onFiles: (([URL]) -> Void)?

    /// The app delegate holds one from the start, and its own initializer has no actor.
    nonisolated override init() { super.init() }

    func start(_ onFiles: @escaping ([URL]) -> Void) {
        self.onFiles = onFiles
        guard !waiting.isEmpty else { return }
        let files = waiting
        waiting = []
        onFiles(files)
    }

    /// Named by `NSMessage` in Info.plist. The pasteboard is only good during the call.
    @objc(sendSubtitles:userData:error:)
    func sendSubtitles(
        _ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>?
    ) {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let files = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        guard !files.isEmpty else { return }
        guard let onFiles else {
            waiting += files
            return
        }
        onFiles(files)
    }
}
