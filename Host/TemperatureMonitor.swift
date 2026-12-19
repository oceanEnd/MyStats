import Foundation

/// Discover working keys on the first sample. Retry the full candidate list
/// if all the previously working sensors in this channel become unavailable.
struct TemperatureChannel {
    private let candidates: [String]
    private var active: [String] = []

    init(_ candidates: [String]) { self.candidates = candidates }

    mutating func mean(read: (String) -> Double?) -> Double? {
        let readings = (active.isEmpty ? candidates : active).compactMap { key -> (key: String, value: Double)? in
            guard let value = read(key), SystemSnapshot.TemperatureReading.accepts(value) else { return nil }
            return (key, value)
        }
        if active.isEmpty || readings.isEmpty { active = readings.map(\.key) }
        guard !readings.isEmpty else { return nil }
        return readings.reduce(0) { $0 + $1.value } / Double(readings.count)
    }
}

final class TemperatureMonitor {
    private var connection: UInt32 = 0
    private var cpu, gpu: TemperatureChannel?

    // Key lists adapted from Stats (Serhiy Mytrovtsiy, MIT).
    // See THIRD_PARTY_NOTICES.md and LICENSES/Stats-MIT.txt.
    // Discover only the current generation's candidates.
    private static let keys: [String: (cpu: [String], gpu: [String])] = [
        "M1": (cpu: ["Tp09", "Tp0T", "Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b"], gpu: ["Tg05", "Tg0D", "Tg0L", "Tg0T"]),
        "M2": (cpu: ["Tp1h", "Tp1t", "Tp1p", "Tp1l", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f", "Tp0j"], gpu: ["Tg0f", "Tg0j"]),
        "M3": (cpu: ["Te05", "Te0L", "Te0P", "Te0S", "Tf04", "Tf09", "Tf0A", "Tf0B", "Tf0D", "Tf0E", "Tf44", "Tf49", "Tf4A", "Tf4B", "Tf4D", "Tf4E"], gpu: ["Tf14", "Tf18", "Tf19", "Tf1A", "Tf24", "Tf28", "Tf29", "Tf2A"]),
        "M4": (cpu: ["Te05", "Te0S", "Te09", "Te0H", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0V", "Tp0Y", "Tp0b", "Tp0e"], gpu: ["Tg0K", "Tg0L", "Tg0d", "Tg0e", "Tg0j", "Tg0k"]),
        "M5": (cpu: ["Tp00", "Tp04", "Tp08", "Tp0C", "Tp0G", "Tp0K", "Tp0O", "Tp0R", "Tp0U", "Tp0X", "Tp0a", "Tp0d", "Tp0g", "Tp0j", "Tp0m", "Tp0p", "Tp0u", "Tp0y"], gpu: ["Tg0U", "Tg0X", "Tg0d", "Tg0g", "Tg0j", "Tg1Y", "Tg1c", "Tg1g"])
    ]

    init() {
        var bytes = [UInt8](repeating: 0, count: 256)
        var size = bytes.count
        guard sysctlbyname("machdep.cpu.brand_string", &bytes, &size, nil, 0) == 0,
              size > 0, size <= bytes.count else { return }
        let brand = String(decoding: bytes.prefix(size).prefix { $0 != 0 }, as: UTF8.self)
        guard let generation = Self.generation(in: brand),
              let candidates = Self.keys[generation] else { return }
        cpu = TemperatureChannel(candidates.cpu)
        gpu = TemperatureChannel(candidates.gpu)
    }

    static func generation(in brand: String) -> String? {
        brand.split(separator: " ").map(String.init).first { keys[$0] != nil }
    }

    deinit { MSCloseSMC(connection) }

    private func read(_ key: String) -> Double? {
        var value = 0.0
        return MSReadSMC(connection, key, &value) ? value : nil
    }

    func sample() -> SystemSnapshot.TemperatureReading? {
        guard cpu != nil || gpu != nil else { return nil }
        if connection == 0 { connection = MSOpenSMC() }
        guard connection != 0 else { return nil }
        let cpuCelsius = cpu?.mean(read: read)
        let gpuCelsius = gpu?.mean(read: read)
        guard cpuCelsius != nil || gpuCelsius != nil else {
            // Retry a lost connection at the next scheduled sample.
            MSCloseSMC(connection)
            connection = 0
            return nil
        }
        return .init(cpuCelsius: cpuCelsius, gpuCelsius: gpuCelsius, sampledAt: Date())
    }
}
