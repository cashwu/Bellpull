import Foundation
import Network
import Synchronization

/// An OpenAI-compatible provider on this Mac that answers every question with the same reply.
final class ReplyServer: Sendable {
    private let listener: NWListener
    private let reply: String
    private let page: String
    private let bodies = Mutex<[String]>([])

    private let held = Mutex<[NWConnection]?>(nil)

    func holdReplies() {
        held.withLock { $0 = [] }
    }

    func releaseReplies() {
        let connections = held.withLock { pending in
            defer { pending = nil }
            return pending ?? []
        }
        for connection in connections { answer(on: connection) }
    }

    var port: UInt16 { listener.port?.rawValue ?? 0 }

    private init(reply: String, page: String) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        self.reply = reply
        self.page = page
    }

    /// `page` is the HTML a browser gets, whatever address it asks for.
    static func start(reply: String = "", page: String = "") async throws -> ReplyServer {
        let server = try ReplyServer(reply: reply, page: page)
        let states = AsyncStream<NWListener.State> { continuation in
            server.listener.stateUpdateHandler = { continuation.yield($0) }
        }
        server.listener.newConnectionHandler = { [weak server] connection in
            connection.start(queue: .global())
            server?.receive(on: connection, after: Data())
        }
        server.listener.start(queue: .global())
        for await state in states {
            if case .failed(let error) = state { throw error }
            if case .ready = state { break }
        }
        return server
    }

    func stop() {
        listener.cancel()
        releaseReplies()
    }

    func asked(_ question: String) -> Bool {
        bodies.withLock { $0.contains { $0.contains(question) } }
    }

    /// The standing instructions sent with a question; a title request only quotes it, so is left out.
    func instructions(asking question: String) -> [String] {
        requests(asking: question).map { $0.messages.first { $0.role == "system" }?.content ?? "" }
    }

    /// The model and the turns sent with a question, without the standing instructions.
    func turns(asking question: String) -> [(model: String, texts: [String])] {
        requests(asking: question).map { request in
            (request.model, request.messages.filter { $0.role != "system" }.map(\.content))
        }
    }

    /// The images each turn carried, without the standing instructions.
    func images(asking question: String) -> [[[String]]] {
        requests(asking: question).map { request in
            request.messages.filter { $0.role != "system" }.map(\.images)
        }
    }

    private func requests(asking question: String) -> [Request] {
        bodies.withLock { $0 }
            .compactMap { try? JSONDecoder().decode(Request.self, from: Data($0.utf8)) }
            .filter { $0.messages.last?.content == question }
    }

    private struct Request: Decodable {
        /// A turn with images is sent as parts, any other as a plain string.
        struct Message: Decodable {
            private struct Part: Decodable {
                struct Image: Decodable { let url: String }
                let text: String?
                let image_url: Image?
            }
            private enum CodingKeys: String, CodingKey { case role, content }

            let role: String
            let content: String
            let images: [String]

            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                role = try container.decode(String.self, forKey: .role)
                if let text = try? container.decode(String.self, forKey: .content) {
                    content = text
                    images = []
                } else {
                    let parts = try container.decode([Part].self, forKey: .content)
                    content = parts.compactMap(\.text).joined()
                    images = parts.compactMap(\.image_url?.url)
                }
            }
        }
        let model: String
        let messages: [Message]
    }

    private func receive(on connection: NWConnection, after earlier: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, ended, error in
            let request = earlier + (data ?? Data())
            if let body = Self.body(of: request) {
                self.bodies.withLock { $0.append(body) }
                let waiting = self.held.withLock { pending in
                    guard pending != nil else { return false }
                    pending?.append(connection)
                    return true
                }
                if !waiting { self.answer(on: connection) }
            } else if request.starts(with: Data("GET ".utf8)), request.suffix(4) == Data("\r\n\r\n".utf8) {
                self.send("text/html; charset=utf-8", self.page, on: connection)
            } else if ended || error != nil {
                connection.cancel()
            } else {
                self.receive(on: connection, after: request)
            }
        }
    }

    /// Nil until the whole request is in; only a question counts, as other tools probe open ports.
    private static func body(of request: Data) -> String? {
        let text = String(decoding: request, as: UTF8.self)
        guard text.hasPrefix("POST /v1/chat/completions "), let head = text.range(of: "\r\n\r\n") else {
            return nil
        }
        let length = text[..<head.lowerBound].components(separatedBy: "\r\n")
            .first { $0.lowercased().hasPrefix("content-length:") }
            .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) }
        let body = text[head.upperBound...]
        guard let length, body.utf8.count >= length else { return nil }
        return String(body)
    }

    private func answer(on connection: NWConnection) {
        let chunk = #"{"choices":[{"delta":{"content":"\#(reply)"}}]}"#
        send("text/event-stream", "data: \(chunk)\n\ndata: [DONE]\n\n", on: connection)
    }

    private func send(_ type: String, _ body: String, on connection: NWConnection) {
        let response = "HTTP/1.1 200 OK\r\nContent-Type: \(type)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(
            content: Data(response.utf8), contentContext: .finalMessage, isComplete: true,
            completion: .contentProcessed { _ in connection.cancel() })
    }
}
