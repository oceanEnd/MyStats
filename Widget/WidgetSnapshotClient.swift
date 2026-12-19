import Foundation

struct WidgetSnapshotClient {
    private static let cacheKey = "lastSnapshot.memory-v2"
    private static let maxBytes = 65_536

    private static func decode(_ data: Data) -> SystemSnapshot? {
        guard data.count <= maxBytes,
              let snapshot = try? JSONDecoder().decode(SystemSnapshot.self, from: data),
              snapshot.isValid, snapshot.latestDate != nil else { return nil }
        return snapshot
    }

    static func cached() -> SystemSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return decode(data)
    }

    static func fetch() async -> SystemSnapshot? {
        await fetch(port: SnapshotEndpoint.port) { data in
            // The widget writes only to its own sandbox.
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    static func fetch(port: UInt16, cache: (Data) -> Void) async -> SystemSnapshot? {
        guard port != 0 else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 2
        configuration.timeoutIntervalForResource = 3
        configuration.connectionProxyDictionary = [:]
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let url = SnapshotEndpoint.url(port: port)
            let (bytes, response) = try await session.bytes(from: url)
            guard let http = response as? HTTPURLResponse, http.url == url,
                  http.statusCode == 200, http.mimeType == "application/json",
                  (1...Int64(maxBytes)).contains(http.expectedContentLength) else { return nil }
            // Limit the stream before allocating the entire response, including
            // when an unexpected local listener sends compressed content.
            var data = Data()
            for try await byte in bytes {
                guard data.count < maxBytes else { return nil }
                data.append(byte)
            }
            guard data.count == http.expectedContentLength, let snapshot = decode(data) else { return nil }
            // Re-encode only known fields, keeping unrecognized values off disk.
            if let validated = try? JSONEncoder().encode(snapshot) { cache(validated) }
            return snapshot
        } catch {
            return nil
        }
    }
}

// A different process can claim the local port. Never follow its redirects.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
