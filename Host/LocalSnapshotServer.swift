import Foundation
import Network

/// All lifecycle calls, snapshot changes and network callbacks use the monitor queue.
final class LocalSnapshotServer {
    private var listener: NWListener?
    private var connections: [UUID: NWConnection] = [:]
    private let queue: DispatchQueue
    private let port: UInt16
    private let maxRequestBytes = 4_096
    var snapshot = SystemSnapshot()
    var onStatus: ((String) -> Void)?
    var boundPort: UInt16? { listener?.port?.rawValue }

    init(queue: DispatchQueue, port: UInt16 = SnapshotEndpoint.port) {
        self.queue = queue
        self.port = port
    }

    func start() {
        guard listener == nil, let endpoint = NWEndpoint.Port(rawValue: port) else { return }
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: endpoint)
            parameters.requiredInterfaceType = .loopback
            let listener = try NWListener(using: parameters)
            self.listener = listener
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                guard let self, let listener, self.listener === listener else { return }
                switch state {
                case .ready:
                    self.onStatus?(String(localized: "The local service is running"))
                case .failed(.posix(.EADDRINUSE)), .waiting(.posix(.EADDRINUSE)):
                    self.stop()
                    self.onStatus?(String(localized: "The local port is in use. Quit any other copy of MyStats."))
                case .failed:
                    self.stop()
                    self.onStatus?(String(localized: "The local service is unavailable"))
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self, weak listener] connection in
                guard let self, let listener, self.listener === listener else {
                    connection.cancel()
                    return
                }
                self.accept(connection)
            }
            listener.start(queue: queue)
        } catch {
            onStatus?(String(localized: "The local service is unavailable"))
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        for id in connections.keys { finish(id) }
    }

    private func accept(_ connection: NWConnection) {
        guard connections.count < 8 else {
            connection.cancel()
            return
        }
        let id = UUID()
        connections[id] = connection
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 3) { [weak self] in self?.finish(id) }
        receive(connection, id: id, buffer: Data())
    }

    private func receive(_ connection: NWConnection, id: UUID, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: maxRequestBytes - buffer.count) {
            [weak self] data, _, complete, error in
            guard let self, self.connections[id] != nil else { return }
            guard error == nil, let data, !data.isEmpty else {
                self.finish(id)
                return
            }
            var buffer = buffer
            buffer.append(data)
            if buffer.range(of: Data("\r\n\r\n".utf8)) != nil {
                let response = self.response(to: buffer)
                connection.send(content: response, contentContext: .finalMessage, isComplete: true,
                                completion: .contentProcessed { [weak self] _ in self?.finish(id) })
            } else if complete || buffer.count == self.maxRequestBytes {
                self.finish(id)
            } else {
                self.receive(connection, id: id, buffer: buffer)
            }
        }
    }

    // One bodyless request per connection. Restrict Host to the bound address
    // and reject browser origins, including requests from other local ports.
    private func permits(_ data: Data) -> Bool {
        guard let port = boundPort, data.suffix(4).elementsEqual("\r\n\r\n".utf8),
              let request = String(data: data.dropLast(4), encoding: .utf8) else { return false }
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
        let status: String
        var body = Data()
        if !permits(request) {
            status = "404 Not Found"
        } else if snapshot.isValid, snapshot.latestDate != nil, let encoded = try? JSONEncoder().encode(snapshot) {
            status = "200 OK"
            body = encoded
        } else {
            status = "503 Service Unavailable"
        }
        let headers = [
            "HTTP/1.1 \(status)", "Content-Type: application/json", "Content-Length: \(body.count)",
            "Cache-Control: no-store", "Connection: close", "", ""
        ]
        var response = Data(headers.joined(separator: "\r\n").utf8)
        response.append(body)
        return response
    }

    private func finish(_ id: UUID) {
        connections.removeValue(forKey: id)?.cancel()
    }
}
