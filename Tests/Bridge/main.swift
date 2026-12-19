import Foundation
import Network
import os

private let sampleTime = Date(timeIntervalSince1970: 1_700_000_000)
private let fixture = SystemSnapshot(
    cpu: .init(utilization: 0.32, average: 0.26, sampledAt: sampleTime),
    memory: .init(total: 16_384, used: 8_192, sampledAt: sampleTime)
)

private func start(_ server: LocalSnapshotServer, on queue: DispatchQueue) -> UInt16? {
    let ready = DispatchSemaphore(value: 0)
    queue.sync {
        server.onStatus = { _ in ready.signal() }
        server.start()
        server.start() // Must be idempotent.
    }
    precondition(ready.wait(timeout: .now() + 5) == .success, "Listener did not settle")
    return queue.sync { server.boundPort }
}

private func checkFetch(_ port: UInt16, expecting expected: SystemSnapshot? = nil) async {
    var saved: SystemSnapshot?
    let result = await WidgetSnapshotClient.fetch(port: port) { data in
        precondition(expected != nil, "Invalid response displaced the last good cache")
        saved = try? JSONDecoder().decode(SystemSnapshot.self, from: data)
    }
    precondition(result == expected && saved == expected)
}

// A stand-in for an unrelated process occupying the local port. Redirects point
// back to this peer so an accidental second request fails the test locally.
private func checkPeer(response: ((UInt16) -> String)?) async throws {
    let queue = DispatchQueue(label: "bridge.tests.peer")
    let ready = DispatchSemaphore(value: 0)
    let parameters = NWParameters.tcp
    parameters.requiredInterfaceType = .loopback
    parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
    let listener = try NWListener(using: parameters)
    let client = OSAllocatedUnfairLock<NWConnection?>(initialState: nil)
    listener.stateUpdateHandler = { state in
        if case .ready = state { ready.signal() }
        if case .failed(let error) = state { fatalError("Test peer failed: \(error)") }
    }
    listener.newConnectionHandler = { [weak listener] connection in
        client.withLock {
            precondition($0 == nil, "Unexpected redirect or second request")
            $0 = connection
        }
        connection.start(queue: queue)
        guard let response, let listener else { return }
        let message = Data(response(listener.port!.rawValue).utf8)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { _, _, _, _ in
            connection.send(content: message, contentContext: .finalMessage, isComplete: true,
                            completion: .contentProcessed { _ in })
        }
    }
    listener.start(queue: queue)
    defer {
        listener.cancel()
        client.withLock { $0?.cancel() }
    }
    precondition(ready.wait(timeout: .now() + 5) == .success)
    let before = DispatchTime.now()
    await checkFetch(listener.port!.rawValue)
    client.withLock { precondition($0 != nil, "Client never connected") }
    if response == nil {
        precondition(DispatchTime.now() >= before + .milliseconds(1_500), "Idle peer closed unexpectedly")
        precondition(DispatchTime.now() < before + .seconds(6), "Resource timeout was ignored")
    }
}

@main
private enum BridgeTests {
    static func main() async throws {
        let queue = DispatchQueue(label: "bridge.tests.host")
        let server = LocalSnapshotServer(queue: queue, port: 0)
        guard let port = start(server, on: queue), port > 0 else { fatalError("No dynamic port") }
        let conflict = LocalSnapshotServer(queue: queue, port: port)
        defer { queue.sync { server.stop(); conflict.stop() } }
        precondition(start(conflict, on: queue) == nil, "Port conflict went unnoticed")
        await checkFetch(port)
        queue.sync { server.snapshot = fixture }
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<4 { group.addTask { await checkFetch(port, expecting: fixture) } }
        }
        print("PASS port conflict, empty host, concurrent fetch and isolated cache writes")

        let probe = try Process.run(URL(fileURLWithPath: "/usr/bin/env"),
                                    arguments: ["python3", "Tests/check_endpoint.py", "--port", String(port)])
        probe.waitUntilExit()
        precondition(probe.terminationStatus == 0, "HTTP checks failed")
        queue.sync { server.snapshot.cpu?.utilization = .nan }
        await checkFetch(port)
        try await checkPeer { port in
            "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:\(port)/other\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        }
        let header = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nConnection: close\r\n"
        let json = String(decoding: try JSONEncoder().encode(fixture), as: UTF8.self)
        let padded = json + String(repeating: " ", count: 65_537 - json.utf8.count)
        for body in ["bad", #"{"version":1}"#, padded] {
            try await checkPeer { _ in header + "Content-Length: \(body.utf8.count)\r\n\r\n" + body }
        }
        try await checkPeer(response: nil)
        print("PASS invalid host data, denied redirect, malformed JSON, empty snapshot, oversized response and idle timeout")
    }
}
