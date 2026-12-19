import Foundation
import Network

/// All lifecycle calls, snapshot changes and network callbacks use the monitor queue.
final class LocalSnapshotServer {
    private var listener: NWListener?
    private var connections: [UUID: NWConnection] = [:]
    private let queue: DispatchQueue
    private let port: UInt16
    private let maxRequestBytes = 4_096
    private let headerEnd = Data("\r\n\r\n".utf8)
    var snapshot = SystemSnapshot()
    var onStatus: ((String) -> Void)?
    var boundPort: UInt16? { listener?.port?.rawValue }

    init(queue: DispatchQueue, port: UInt16 = SystemSnapshot.defaultPort) {
        self.queue = queue
        self.port = port
    }

    func start() {
        guard listener == nil, let endpoint = NWEndpoint.Port(rawValue: port) else { return }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: endpoint)
        parameters.requiredInterfaceType = .loopback
        let unavailable: String.LocalizationValue = "The local service is unavailable"
        guard let server = try? NWListener(using: parameters) else { return stop(reporting: unavailable) }
        listener = server
        server.stateUpdateHandler = { [weak self, weak server] state in
            guard let self, let server, self.listener === server else { return }
            switch state {
            case .ready: self.onStatus?(String(localized: "The local service is running"))
            case .failed(.posix(.EADDRINUSE)), .waiting(.posix(.EADDRINUSE)):
                self.stop(reporting: "The local port is in use. Quit any other copy of MyStats.")
            case .failed: self.stop(reporting: unavailable)
            default: break
            }
        }
        server.newConnectionHandler = { [weak self, weak server] connection in
            guard let self, let server, self.listener === server, self.connections.count < 8 else {
                return connection.cancel()
            }
            let id = UUID()
            self.connections[id] = connection
            connection.start(queue: self.queue)
            self.queue.asyncAfter(deadline: .now() + 3) { [weak self] in self?.finish(id) }
            self.receive(id)
        }
        server.start(queue: queue)
    }

    func stop(reporting error: String.LocalizationValue? = nil) {
        listener?.cancel()
        listener = nil
        for id in connections.keys { finish(id) }
        if let error { onStatus?(String(localized: error)) }
    }

    private func finish(_ id: UUID) {
        connections.removeValue(forKey: id)?.cancel()
    }

    private func receive(_ id: UUID, buffer: Data = Data()) {
        connections[id]?.receive(minimumIncompleteLength: 1, maximumLength: maxRequestBytes - buffer.count) {
            [weak self] data, _, complete, error in
            guard let self, let connection = self.connections[id] else { return }
            guard error == nil, let data, !data.isEmpty else { return self.finish(id) }
            let request = buffer + data
            if request.range(of: self.headerEnd) == nil {
                guard !complete, request.count < self.maxRequestBytes else { return self.finish(id) }
                return self.receive(id, buffer: request)
            }
            connection.send(content: self.response(to: request), contentContext: .finalMessage, isComplete: true,
                            completion: .contentProcessed { [weak self] _ in self?.finish(id) })
        }
    }

    // One bodyless request per connection. Restrict Host to the bound address
    // and reject browser origins, including requests from other local ports.
    private func permits(_ data: Data) -> Bool {
        guard let port = boundPort, data.suffix(headerEnd.count) == headerEnd,
              let request = String(data: data.dropLast(headerEnd.count), encoding: .utf8) else { return false }
        let lines = request.components(separatedBy: "\r\n")
        guard let first = lines.first,
              first == "GET /snapshot HTTP/1.1" || first == "GET /snapshot HTTP/1.0" else { return false }
        var hasHost = false
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, !pair[0].isEmpty, !pair[0].contains(where: \.isWhitespace) else { return false }
            let value = pair[1].trimmingCharacters(in: .whitespaces)
            switch pair[0].lowercased() {
            case "host":
                guard !hasHost, value == "127.0.0.1" || value == "127.0.0.1:\(port)" else { return false }
                hasHost = true
            case "origin", "transfer-encoding": return false
            case "content-length" where value != "0": return false
            default: break
            }
        }
        return hasHost || first.hasSuffix("HTTP/1.0")
    }

    private func response(to request: Data) -> Data {
        func reply(_ status: String, body: Data = Data()) -> Data {
            let headers = [
                "HTTP/1.1 \(status)", "Content-Type: application/json", "Content-Length: \(body.count)",
                "Cache-Control: no-store", "Connection: close"
            ]
            return Data(headers.joined(separator: "\r\n").utf8) + headerEnd + body
        }
        guard permits(request) else { return reply("404 Not Found") }
        guard snapshot.isValid, snapshot.latestDate != nil,
              let body = try? JSONEncoder().encode(snapshot) else { return reply("503 Service Unavailable") }
        return reply("200 OK", body: body)
    }
}
