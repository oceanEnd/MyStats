import Foundation

enum WidgetSnapshotClient {
    private static let cacheKey = "lastSnapshot.memory-v2"
    private static let maxBytes = 65_536

    private static func decode(_ data: Data) -> SystemSnapshot? {
        guard data.count <= maxBytes, let snapshot = try? JSONDecoder().decode(SystemSnapshot.self, from: data),
              snapshot.isValid, snapshot.latestDate != nil else { return nil }
        return snapshot
    }

    static func cached() -> SystemSnapshot? {
        UserDefaults.standard.data(forKey: cacheKey).flatMap(decode)
    }

    // The widget writes only to its own sandbox. Tests supply an isolated cache.
    static func fetch(port: UInt16 = SystemSnapshot.defaultPort,
                      cache: (Data) -> Void = { UserDefaults.standard.set($0, forKey: cacheKey) }) async -> SystemSnapshot? {
        guard port != 0 else { return nil }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2
        config.timeoutIntervalForResource = 3
        config.connectionProxyDictionary = [:]
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let url = URL(string: "http://127.0.0.1:\(port)/snapshot")!
        guard let (bytes, response) = try? await session.bytes(from: url, delegate: NoRedirects()),
              let http = response as? HTTPURLResponse, http.url == url, http.statusCode == 200,
              http.mimeType == "application/json", (1...Int64(maxBytes)).contains(http.expectedContentLength) else {
            return nil
        }
        // Read at most one byte past the declared length, including decompressed responses.
        let stream = bytes.prefix(Int(http.expectedContentLength) + 1)
        let body = try? await stream.reduce(into: Data()) { $0.append($1) }
        guard let body, body.count == http.expectedContentLength, let snapshot = decode(body) else { return nil }
        // Re-encode only known fields, keeping unrecognized values off disk.
        if let validated = try? JSONEncoder().encode(snapshot) { cache(validated) }
        return snapshot
    }
}

// A different process can claim the local port. Never follow its redirects.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
