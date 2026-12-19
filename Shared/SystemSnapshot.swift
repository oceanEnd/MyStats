import Foundation

struct SystemSnapshot: Codable, Equatable {
    static let schemaVersion = 1
    var version = schemaVersion
    var cpu: CPUReading?
    var memory: MemoryReading?
    var gpu: GPUReading?
    // nil flag in older v1 caches means disabled. Enabled + nil reading means unavailable.
    var temperatureEnabled: Bool?
    var temperature: TemperatureReading?

    struct TemperatureReading: Codable, Equatable {
        var cpuCelsius: Double?
        var gpuCelsius: Double?
        var sampledAt: Date

        static func accepts(_ celsius: Double) -> Bool {
            celsius.isFinite && (10...120).contains(celsius)
        }
    }

    struct GPUReading: Codable, Equatable {
        var utilization: Double
        var sampledAt: Date
    }

    struct CPUReading: Codable, Equatable {
        var utilization: Double
        var average: Double
        var sampledAt: Date
    }

    struct MemoryReading: Codable, Equatable {
        var total: UInt64
        var used: UInt64
        var swapUsed: UInt64?
        var pressure: Pressure?
        var sampledAt: Date

        var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
    }

    enum Pressure: String, Codable {
        case normal = "Normal"
        case warning = "Warning"
        case critical = "Critical"
    }

    /// Only the core CPU and memory measurements establish freshness for the widget.
    var latestDate: Date? {
        [cpu?.sampledAt, memory?.sampledAt].compactMap { $0 }.max()
    }

    /// Validate both live and cached values before formatting dates or percentages.
    /// Empty snapshots are valid placeholders but do not establish freshness.
    var isValid: Bool {
        guard version == Self.schemaVersion else { return false }
        let dates = [cpu?.sampledAt, memory?.sampledAt, gpu?.sampledAt, temperature?.sampledAt]
        for case let date? in dates {
            guard date.timeIntervalSinceReferenceDate.isFinite,
                  (Date.distantPast...Date.distantFuture).contains(date) else { return false }
        }
        if let cpu {
            guard (0...1).contains(cpu.utilization), (0...1).contains(cpu.average) else { return false }
        }
        if let gpu, !(0...1).contains(gpu.utilization) { return false }
        if let memory, memory.total == 0 || memory.used > memory.total { return false }
        if let temperature {
            let readings = [temperature.cpuCelsius, temperature.gpuCelsius].compactMap { $0 }
            guard !readings.isEmpty, readings.allSatisfy(TemperatureReading.accepts) else { return false }
        }
        return true
    }
}

enum SnapshotEndpoint {
    static let port: UInt16 = 49761
    static let url = url(port: port)

    static func url(port: UInt16) -> URL {
        URL(string: "http://127.0.0.1:\(port)/snapshot")!
    }
}
