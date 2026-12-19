import Foundation

@main enum SnapshotCompatibilityProbe {
    static func main() throws {
        // Removed fields in an older v1 cache must not prevent decoding CPU and memory.
        let data = Data("""
        {
          "version":1,
          "cpu":{"utilization":0.25,"average":0.2,"sampledAt":0},
          "memory":{"total":100,"used":50,"sampledAt":1},
          "powerEnabled":true,"power":{"cpuWatts":2,"sampledAt":0}
        }
        """.utf8)
        var snapshot = try JSONDecoder().decode(SystemSnapshot.self, from: data)
        precondition(snapshot.isValid && snapshot.cpu?.utilization == 0.25 && snapshot.memory?.fraction == 0.5)
        precondition(snapshot.latestDate == Date(timeIntervalSinceReferenceDate: 1))
        precondition(snapshot.temperatureEnabled == nil)
        let encoded = try JSONEncoder().encode(snapshot)
        let object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        precondition(object["power"] == nil && object["powerEnabled"] == nil)

        let timestamp = Date(timeIntervalSinceReferenceDate: 2)
        snapshot.temperatureEnabled = true
        precondition(snapshot.temperature == nil && snapshot.isValid)
        snapshot.temperature = .init(cpuCelsius: 42, gpuCelsius: nil, sampledAt: timestamp)
        snapshot.gpu = .init(utilization: 1, sampledAt: timestamp)
        let decoded = try JSONDecoder().decode(SystemSnapshot.self, from: JSONEncoder().encode(snapshot))
        precondition(decoded == snapshot && decoded.isValid)
        precondition(decoded.latestDate == decoded.memory?.sampledAt)

        // Start each mutation from the same valid object to isolate the failing field.
        func rejected(_ mutate: (inout SystemSnapshot) -> Void) -> Bool {
            var invalid = decoded
            mutate(&invalid)
            return !invalid.isValid
        }
        precondition(rejected { $0.version += 1 })
        precondition(rejected { $0.cpu?.average = .nan })
        precondition(rejected { $0.cpu?.utilization = -0.1 })
        precondition(rejected { $0.gpu?.utilization = 1.1 })
        precondition(rejected { $0.memory?.total = 0 })
        precondition(rejected { $0.memory?.used = 101 })
        precondition(rejected { $0.temperature?.cpuCelsius = nil })
        precondition(rejected { $0.temperature?.gpuCelsius = .infinity })
        precondition(rejected { $0.temperature?.cpuCelsius = 999 })
        precondition(rejected { $0.cpu?.sampledAt = Date(timeIntervalSinceReferenceDate: 1e100) })
        precondition(rejected { $0.memory?.sampledAt = Date(timeIntervalSinceReferenceDate: -.infinity) })
        precondition(rejected { $0.gpu?.sampledAt = Date(timeIntervalSinceReferenceDate: .nan) })
        precondition(rejected { $0.temperature?.sampledAt = Date(timeIntervalSinceReferenceDate: -1e100) })

        let placeholder = SystemSnapshot()
        precondition(placeholder.isValid && placeholder.latestDate == nil)
        print("PASS v1 cache compatibility, round-trip, freshness, invalid readings and dates")
    }
}
