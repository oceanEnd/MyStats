import Foundation

struct SystemSnapshot: Codable, Equatable {
    static let schemaVersion = 1
    static let defaultPort: UInt16 = 49761
    var version = schemaVersion
    var cpu: CPUReading?
    var memory: MemoryReading?
    var gpu: GPUReading?
    // nil flag in older v1 caches means disabled. Enabled + nil reading means unavailable.
    var temperatureEnabled: Bool?
    var temperature: TemperatureReading?

    struct TemperatureReading: Codable, Equatable {
        var cpuCelsius, gpuCelsius: Double?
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
        var utilization, average: Double
        var sampledAt: Date
    }

    struct MemoryReading: Codable, Equatable {
        var total, used: UInt64
        var swapUsed: UInt64?
        var pressure: Pressure?
        var sampledAt: Date

        var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
    }

    enum Pressure: String, Codable {
        case normal = "Normal", warning = "Warning", critical = "Critical"
    }

    /// Only the core CPU and memory measurements establish freshness for the widget.
    var latestDate: Date? {
        [cpu?.sampledAt, memory?.sampledAt].compactMap { $0 }.max()
    }

    /// Validate both live and cached values before formatting dates or percentages.
    /// Empty snapshots are valid placeholders but do not establish freshness.
    var isValid: Bool {
        guard version == Self.schemaVersion else { return false }
        let dates = [cpu?.sampledAt, memory?.sampledAt, gpu?.sampledAt, temperature?.sampledAt].compactMap { $0 }
        let loads = [cpu?.utilization, cpu?.average, gpu?.utilization].compactMap { $0 }
        guard dates.allSatisfy({ date in
            date.timeIntervalSinceReferenceDate.isFinite && (Date.distantPast...Date.distantFuture).contains(date)
        }), loads.allSatisfy((0...1).contains) else { return false }
        if let memory, memory.total == 0 || memory.used > memory.total { return false }
        guard let temperature else { return true }
        let readings = [temperature.cpuCelsius, temperature.gpuCelsius].compactMap { $0 }
        return !readings.isEmpty && readings.allSatisfy(TemperatureReading.accepts)
    }
}
