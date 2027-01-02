import Foundation

public enum SpeedtestCommand: String, Sendable {
    case index, history

    /// The legacy LocalStorage representation uses bytes per second and ISO 8601 dates.
    public struct Result: Codable, Sendable, Equatable {
        public let id: String
        public let date: String
        public let download, upload, ping, jitter: Double
        public let packetLoss: Double?
        public let isp, server: String
        public let url: String?

        public var timestamp: Date? {
            (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(date)) ??
                (try? Date.ISO8601FormatStyle().parse(date))
        }

        public var summary: String {
            "↓ \(Self.mbps(download)) Mbps  ↑ \(Self.mbps(upload)) Mbps  ·  \(Self.latency(ping)) ms"
        }

        public static func latency(_ milliseconds: Double) -> String {
            milliseconds.formatted(.number.precision(.fractionLength(1)))
        }

        public static func mbps(_ bytes: Double) -> String {
            (bytes / 125000).formatted(.number.precision(.fractionLength(0...2)))
        }
    }
}

extension SpeedtestCommand {
    public enum Progress: Sendable {
        case starting, ping(Double), download(Double), upload(Double)
    }

    struct Event: Decodable {
        struct Ping: Decodable { let latency: Double; let jitter: Double? }
        struct Speed: Decodable { let bandwidth: Double }
        struct Server: Decodable { let name: String; let location: String? }
        struct Link: Decodable { let id: String; let url: String? }
        let type: String
        let ping: Ping?
        let download, upload: Speed?
        let server: Server?
        let result: Link?
        let packetLoss: Double?
        let isp: String?

        func finished(at date: Date) throws -> Result {
            guard let result, !result.id.isEmpty, let ping, let jitter = ping.jitter,
                  let download, let upload, let server, let isp,
                  [download.bandwidth, upload.bandwidth, ping.latency, jitter].allSatisfy({ $0 >= 0 })
            else { throw CocoaError(.fileReadCorruptFile) }
            return Result(id: result.id, date: date.ISO8601Format(.init(includingFractionalSeconds: true)),
                download: download.bandwidth, upload: upload.bandwidth, ping: ping.latency,
                jitter: jitter, packetLoss: packetLoss, isp: isp,
                server: [server.name, server.location ?? ""].filter { !$0.isEmpty }.joined(separator: ", "), url: result.url)
        }
    }
}
