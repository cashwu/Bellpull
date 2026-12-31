import CoreServices
import Foundation
import OSLog

/// The one owner of the chosen folders' images and the text recognized in them.
@MainActor
@Observable
final class ScreenshotLibrary {
    typealias Recognize = @Sendable (URL) async throws -> String
    /// Given a path and its `st_flags`.
    typealias IsCloudOnly = @Sendable (_ path: String, _ flags: UInt32) -> Bool

    /// Nil until the first read finishes, and while the library is off.
    private(set) var results: ScreenshotResults?

    @ObservationIgnored private var folders: [URL]?
    @ObservationIgnored private var hasApplied = false
    @ObservationIgnored private var query = ScreenshotQuery("")
    @ObservationIgnored private var configuring: Task<Void, Never>?
    @ObservationIgnored private var publishing: Task<Void, Never>?
    @ObservationIgnored private var scanning: Task<Void, Never>?
    @ObservationIgnored private var needsScan = false
    @ObservationIgnored private var recognizing: Task<Void, Never>?
    @ObservationIgnored private var needsRecognition = false
    @ObservationIgnored private var retries: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var watcher: FileSystemWatcher?
    @ObservationIgnored private var watchedPaths: Set<String> = []
    /// The last read without its images, to tell which changes matter.
    @ObservationIgnored private var lastScan = ScreenshotScan()

    private let index: ScreenshotIndex
    private let scanner: ScreenshotScanner
    private let recognize: Recognize
    private let isIdle: () -> Bool
    private let wait: @MainActor (Duration) async throws -> Void
    @ObservationIgnored private let events = DispatchQueue(
        label: "com.bellpull.screenshots.events", qos: .utility)

    private static let pause = Duration.milliseconds(250)
    private static let idleWindow = Duration.seconds(2)
    private static let retryDelay = Duration.seconds(30)
    private static let logger = Logger(subsystem: "com.bellpull", category: "Screenshots")

    init(
        directory: URL = AppPaths.applicationSupport().appending(
            path: "Screenshots", directoryHint: .isDirectory),
        recognize: @escaping Recognize = {
            try await ClipboardTextWorker.extract(
                at: $0, isPDF: false, executable: HelperExecutable.clipboard)
        },
        isIdle: @escaping () -> Bool = { ClipboardTextIndexer.isSystemIdle },
        wait: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        isCloudOnly: @escaping IsCloudOnly = { _, flags in flags & UInt32(SF_DATALESS) != 0 }
    ) {
        self.recognize = recognize
        self.isIdle = isIdle
        self.wait = wait
        scanner = ScreenshotScanner(isCloudOnly: isCloudOnly)
        index = ScreenshotIndex(directory: directory, scanner: scanner)
    }

    isolated deinit { cancelAll() }

    /// Nil turns the library off and deletes the recognized text.
    func apply(folders: [URL]?) {
        guard !hasApplied || folders != self.folders else { return }
        hasApplied = true
        self.folders = folders
        results = nil
        publishing?.cancel()
        scanning?.cancel()
        scanning = nil
        recognizing?.cancel()
        if folders == nil { cancelAll() }
        // In turn, never skipping one: folders removed and put back still lose their text between.
        configuring = Task { [index, previous = configuring] in
            await previous?.value
            await index.configure(folders)
        }
        refresh()
    }

    func search(_ query: String) {
        self.query = ScreenshotQuery(query)
        publish()
    }

    /// Reads the folders again.
    func refresh() {
        guard folders != nil else { return }
        needsScan = true
        guard scanning == nil else { return }
        scanning = Task { [weak self] in
            while !Task.isCancelled, let self, needsScan {
                needsScan = false
                await scan()
            }
            if !Task.isCancelled { self?.scanning = nil }
        }
    }

    /// Stops recognition when the app quits. The text stays for the next launch.
    func stop() {
        folders = nil
        cancelAll()
    }

    /// Returns once nothing is being read, recognized or searched.
    func waitUntilSettled() async {
        while let task = scanning ?? recognizing ?? retries.first?.value ?? publishing ?? configuring {
            await task.value
            // A cancelled task leaves its slot to whoever replaced it.
            if publishing == task { publishing = nil }
            if configuring == task { configuring = nil }
            if task.isCancelled, recognizing == task { recognizing = nil }
        }
    }

    private func cancelAll() {
        for task in [publishing, scanning, recognizing] + Array(retries.values) { task?.cancel() }
        scanning = nil
        retries = [:]
        watcher = nil
        watchedPaths = []
        lastScan = ScreenshotScan()
    }

    private func publish() {
        publishing?.cancel()
        guard folders != nil else { return }
        publishing = Task { [weak self, index, query, configuring] in
            await configuring?.value
            let results = await index.results(for: query)
            guard let self, !Task.isCancelled, let results, results != self.results else { return }
            self.results = results
        }
    }

    private func scan() async {
        guard let folders else { return }
        await configuring?.value
        // Taken before the read, so a change made during it is replayed.
        let eventID = FSEventsGetCurrentEventId()
        guard var scan = try? await scanner.scan(folders.map(\.path)) else { return }
        await index.apply(scan)
        guard !Task.isCancelled else { return }
        scan.entries = []
        scan.listings = [:]
        lastScan = scan
        watch(Set(folders.map(\.path)).union(scan.resolved.values), since: eventID)
        publish()
        scheduleRecognition()
    }

    private func watch(_ paths: Set<String>, since eventID: FSEventStreamEventId) {
        guard paths != watchedPaths else { return }
        watchedPaths = paths
        watcher = nil
        guard !paths.isEmpty else { return }
        watcher = FileSystemWatcher(paths: paths.sorted(), since: eventID, queue: events) {
            [weak self] batch in
            let batch = batch.filter { !$0.has(kFSEventStreamEventFlagHistoryDone) }
            guard !batch.isEmpty else { return }
            Task { @MainActor in self?.noteChanges(batch) }
        }
    }

    private func noteChanges(_ batch: [FileSystemWatcher.Event]) {
        let matters = batch.contains { event in
            let path =
                event.path.count > 1 && event.path.hasSuffix("/")
                ? String(event.path.dropLast()) : event.path
            return !lastScan.ignoresChanges(in: path)
        }
        if matters { refresh() }
    }

    private func scheduleRecognition() {
        guard folders != nil else { return }
        needsRecognition = true
        if let recognizing, !recognizing.isCancelled { return }
        let wait = wait
        recognizing = Task(priority: .background) { [weak self, previous = recognizing] in
            // The cancelled one may still be ending its helper, and only one runs at a time.
            await previous?.value
            while !Task.isCancelled {
                do { try await wait(Self.pause) } catch { return }
                guard let self else { return }
                needsRecognition = false
                guard let entry = await index.next() else {
                    guard !Task.isCancelled else { return }
                    // A file that changed or left while it queued.
                    publish()
                    if needsRecognition { continue }
                    recognizing = nil
                    return
                }
                guard isIdle() else {
                    do { try await wait(Self.idleWindow) } catch { return }
                    continue
                }
                await recognize(entry)
            }
        }
    }

    private func recognize(_ entry: ScreenshotEntry) async {
        var text: String?
        do {
            text = try await recognize(entry.image.url)
        } catch {
            guard !Task.isCancelled else { return }
            Self.logger.error(
                "Screenshot recognition failed: \(String(describing: error), privacy: .private)")
        }
        let outcome = await index.finish(entry, text: text)
        // Even when cancelled meanwhile: the failure is noted, and only its retry clears it.
        if case .retry(let id) = outcome, folders != nil { retry(entry.path, id: id) }
        guard !Task.isCancelled else { return }
        publish()
    }

    private func retry(_ path: String, id: UUID) {
        retries[id] = Task { [weak self, wait, index] in
            do { try await wait(Self.retryDelay) } catch { return }
            await index.allowRetry(id, at: path)
            guard let self, !Task.isCancelled else { return }
            retries[id] = nil
            scheduleRecognition()
        }
    }
}
