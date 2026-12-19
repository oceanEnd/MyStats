import Foundation

final class SMCReader {
    private let connection: UInt32

    init?() {
        connection = MSOpenSMC()
        if connection == 0 { return nil }
    }

    deinit { MSCloseSMC(connection) }

    func read(_ key: String) -> Double? {
        var value = 0.0
        return MSReadSMC(connection, key, &value) ? value : nil
    }
}

/// Discover available keys during the first sample. If a channel disappears,
/// try its original candidate list again on the next scheduled sample.
struct TemperatureChannel {
    private let candidates: [String]
    private var active: [String]?

    init(_ candidates: [String]) {
        self.candidates = candidates
    }

    mutating func mean(read: (String) -> Double?) -> Double? {
        var sum = 0.0
        var count = 0
        var available: [String] = []
        for key in active ?? candidates {
            guard let value = read(key), SystemSnapshot.TemperatureReading.accepts(value) else { continue }
            if active == nil { available.append(key) }
            sum += value
            count += 1
        }
        guard count > 0 else {
            active = nil
            return nil
        }
        if active == nil { active = available }
        return sum / Double(count)
    }
}

final class TemperatureMonitor {
    private var reader: SMCReader?
    private var cpu: TemperatureChannel?
    private var gpu: TemperatureChannel?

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

    func sample() -> SystemSnapshot.TemperatureReading? {
        guard cpu != nil || gpu != nil else { return nil }
        if reader == nil { reader = SMCReader() }
        guard let reader else { return nil }
        // Arithmetic mean of available physical core/die sensors, excluding
        // proximity and battery keys. Missing channels do not enter the mean.
        let cpuCelsius = cpu?.mean(read: reader.read)
        let gpuCelsius = gpu?.mean(read: reader.read)
        guard cpuCelsius != nil || gpuCelsius != nil else {
            // Reopen a lost connection only on a future sampling tick.
            self.reader = nil
            return nil
        }
        return .init(cpuCelsius: cpuCelsius, gpuCelsius: gpuCelsius, sampledAt: Date())
    }
}
