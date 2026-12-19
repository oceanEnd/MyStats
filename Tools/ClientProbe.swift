import Foundation

@main enum ClientProbe {
    static func main() async throws {
        if CommandLine.arguments.contains("--offline") {
            let fresh = await WidgetSnapshotClient.fetch()
            precondition(fresh == nil, "Host should be offline")
            precondition(WidgetSnapshotClient.cached()?.isValid == true)
            print("PASS offline fetch keeps last successful cache")
        } else if CommandLine.arguments.contains("--cache") {
            guard let cached = WidgetSnapshotClient.cached(), cached.isValid, cached.latestDate != nil else {
                fatalError("No valid persisted cache")
            }
            print("PASS persisted cache survives a separate process")
        } else {
            guard let fresh = await WidgetSnapshotClient.fetch(), fresh.isValid,
                  fresh.cpu != nil, fresh.memory != nil else {
                fatalError("Wait for MyStats to collect CPU and memory, then try again")
            }
            guard WidgetSnapshotClient.cached() == fresh else { fatalError("Cache mismatch") }
            let data = try JSONEncoder().encode(fresh)
            let roundtrip = try JSONDecoder().decode(SystemSnapshot.self, from: data)
            precondition(roundtrip == fresh)
            print("PASS URLSession fetch, cache and Codable round-trip")
        }
    }
}
