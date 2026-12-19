import Foundation

/// Fixture-driven tests. No host metrics, sensor connections, preferences or timers.
@main enum SamplingTests {
    static func main() {
        testCPU()
        testGPU()
        testTemperatureChannel()
        testSMCDecoder()
        precondition(MSGetSensorAudit().smcOpenAttempts == 0)
        print("PASS CPU rollover and moving average, GPU percentages, temperature channels and SMC formats")
    }

    static func testCPU() {
        var history = CPUUsageHistory()
        let date = Date(timeIntervalSinceReferenceDate: 10)
        precondition(history.observe((.max, .max, .max, .max), at: date) == nil)
        // Deltas are 1 user, 1 system, 3 idle and 1 nice even through rollover.
        let first = history.observe((0, 0, 2, 0), at: date)
        precondition(first == .init(utilization: 0.5, average: 0.5, sampledAt: date))
        precondition(history.observe((0, 0, 2, 0), at: date) == nil)
        precondition(history.observe((0, 0, 3, 0), at: date)?.average == 0.25)

        precondition(history.observe(nil, at: date) == nil)
        precondition(history.observe((0, 0, 0, 0), at: date) == nil)
        let wide = history.observe((.max, .max, .max, .max), at: date)
        precondition(wide?.utilization == 0.75 && wide?.average == 0.75)
        for idle in UInt32(0)..<30 {
            let next = history.observe((.max, .max, idle, .max), at: date)
            precondition(next?.utilization == 0)
            if idle == 29 { precondition(next?.average == 0) }
        }
    }

    static func testGPU() {
        precondition(GPUMonitor.utilization(from: 0) == 0)
        precondition(GPUMonitor.utilization(from: 52.5) == 0.525)
        precondition(GPUMonitor.utilization(from: 100) == 1)
        let invalid: [Any?] = [nil, false, true, "10", -1, 101, Double.infinity, Double.nan]
        for value in invalid { precondition(GPUMonitor.utilization(from: value) == nil) }
    }

    static func testTemperatureChannel() {
        precondition(TemperatureMonitor.generation(in: "Apple M1") == "M1")
        precondition(TemperatureMonitor.generation(in: "Apple M5 Max") == "M5")
        precondition(TemperatureMonitor.generation(in: "Apple M10") == nil)
        precondition(TemperatureMonitor.generation(in: "Intel Core") == nil)

        var channel = TemperatureChannel(["a", "b", "c", "d", "e", "f"])
        var values: [String: Double] = ["a": 10, "b": 120, "c": .nan, "d": 9, "e": 121]
        var reads: [String] = []
        func read(_ key: String) -> Double? {
            reads.append(key)
            return values[key]
        }
        precondition(channel.mean(read: read) == 65)
        reads.removeAll()
        values = ["a": 48]
        precondition(channel.mean(read: read) == 48)
        precondition(reads == ["a", "b"])
        values = [:]
        precondition(channel.mean(read: read) == nil)
        values = ["c": 40]
        precondition(channel.mean(read: read) == 40)
    }

    static func testSMCDecoder() {
        func decode(_ type: String, _ payload: [UInt8]) -> Double? {
            let code = type.utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            var result = 0.0
            return MSDecodeSMC(code, payload, payload.count, &result) ? result : nil
        }
        precondition(decode("sp78", [0xFF, 0x80]) == -0.5)
        precondition(decode("fp88", [0xFF, 0x80]) == 255.5)
        precondition(decode("flt ", withUnsafeBytes(of: Float(42.5)) { Array($0) }) == 42.5)
        precondition(decode("flt ", withUnsafeBytes(of: Float.nan) { Array($0) }) == nil)
        precondition(decode("flt ", [0, 0]) == nil)
        precondition(decode("sp78", [0]) == nil)
        precondition(decode("ui16", [0, 1]) == nil)
    }
}
