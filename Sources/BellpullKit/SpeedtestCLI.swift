import CryptoKit
import Foundation

/// A new verified copy per run prevents replacing the selected file between validation and launch.
public struct SpeedtestCLI: Sendable {
    public static let version = "1.2.0"
    private static let digest = "0835368cb794a0b3652572e34cd6367b849adf66c5649ff6e209b248cd9c2af0"
    private let file: URL
    private let expected: String

    public init(file: URL) {
        self.file = file
        expected = Self.digest
    }

    #if DEBUG
    public init(fixture: URL, digest: String) {
        file = fixture
        expected = digest
    }
    #endif

    public enum Failure: Error { case verification, invalidResult, exit }

    @concurrent public func run(
        now: @Sendable () -> Date, authorized: @MainActor @Sendable () -> Bool,
        progress: @MainActor @Sendable (SpeedtestCommand.Progress) -> Void
    ) async throws -> SpeedtestCommand.Result {
        guard await authorized() else { throw CancellationError() }
        let info = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard info.isRegularFile == true, let size = info.fileSize, size <= 32 * 1024 * 1024 else { throw Failure.verification }
        let bytes = try Data(contentsOf: file)
        guard SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == expected else {
            throw Failure.verification
        }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appending(path: UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: dir) }
        let executable = dir.appending(path: "speedtest")
        try bytes.write(to: executable, options: .withoutOverwriting)
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: executable.path)
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = ["--format", "json", "--progress", "--accept-license", "--accept-gdpr"]
        process.environment = ["HOME": dir.path, "PATH": "/usr/bin:/bin", "XDG_CONFIG_HOME": dir.path]
        process.currentDirectoryURL = dir
        process.standardOutput = pipe
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard await authorized() else { throw CancellationError() }
        try Task.checkCancellation()
        try process.run()
        return try await withTaskCancellationHandler {
            defer {
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                process.waitUntilExit()
            }
            var final: SpeedtestCommand.Result?
            let decoder = JSONDecoder()
            for try await line in pipe.fileHandleForReading.bytes.lines {
                try Task.checkCancellation()
                guard line.utf8.count <= 65536 else { throw Failure.invalidResult }
                let event = try decoder.decode(SpeedtestCommand.Event.self, from: Data(line.utf8))
                switch event.type {
                case "testStart": await progress(.starting)
                case "ping":
                    guard let ping = event.ping else { throw Failure.invalidResult }
                    await progress(.ping(ping.latency))
                case "download":
                    guard let speed = event.download else { throw Failure.invalidResult }
                    await progress(.download(speed.bandwidth))
                case "upload":
                    guard let speed = event.upload else { throw Failure.invalidResult }
                    await progress(.upload(speed.bandwidth))
                case "result":
                    if final == nil { final = try event.finished(at: now()) }
                case "log" where !line.contains("\"error\""): continue
                default: throw Failure.invalidResult
                }
            }
            process.waitUntilExit()
            try Task.checkCancellation()
            guard process.terminationStatus == 0 else { throw Failure.exit }
            guard let final else { throw Failure.invalidResult }
            return final
        } onCancel: {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }
}
