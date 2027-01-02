import Foundation
import ProcessIO

public struct UUIDCommand: Codable, Sendable {
    public let command: String
    public let arguments: [String: String]
    public let uppercase: Bool
    public let namespace: String
    public let base32: Bool

    public init(command: String, arguments: [String: String], uppercase: Bool, namespace: String, base32: Bool) {
        self.command = command
        self.arguments = arguments
        self.uppercase = uppercase
        self.namespace = namespace
        self.base32 = base32
    }

    public enum Failure: String, Error, Codable, Sendable {
        case count, namespace, name, prefix, uuid, typeID, unknown
    }

    public struct Reply: Codable, Sendable {
        public let values: [String]
        public let failure: Failure?
    }

    public static func run(_ handle: (Self) throws(Failure) -> [String]) throws {
        if let input = try PipeFraming.read(Self.self, from: .standardInput, maximum: Hello.maximumFrameBytes) {
            let reply: Reply
            do { reply = Reply(values: try handle(input), failure: nil) }
            catch { reply = Reply(values: [], failure: error) }
            try PipeFraming.write(reply, to: .standardOutput, maximum: Hello.maximumFrameBytes)
        }
    }
}
