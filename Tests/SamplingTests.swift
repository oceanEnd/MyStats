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
        let valid: [(Any, Double)] = [(0, 0), (52.5, 0.525), (100, 1)]
        for (value, fraction) in valid { precondition(GPUMonitor.utilization(from: value) == fraction) }
        let invalid: [Any?] = [nil, false, true, "10", -1, 101, Double.infinity, Double.nan]
        for value in invalid { precondition(GPUMonitor.utilization(from: value) == nil) }
    }

    static func testTemperatureChannel() {
        let chips = [("Apple M1", "M1"), ("Apple M5 Max", "M5"), ("Apple M10", nil), ("Intel Core", nil)]
        for (brand, chip) in chips { precondition(TemperatureMonitor.generation(in: brand) == chip, brand) }

        var channel = TemperatureChannel(["a", "b", "c", "d", "e", "f"])
        let values: [String: Double] = ["a": 10, "b": 120, "c": .nan, "d": 9, "e": 121]
        precondition(channel.mean { values[$0] } == 65)
        var reads: [String] = []
        let cached = channel.mean { key in
            reads.append(key)
            return key == "a" ? 48 : nil
        }
        precondition(cached == 48 && reads == ["a", "b"])
        precondition(channel.mean { _ in nil } == nil)
        precondition(channel.mean { $0 == "c" ? 40 : nil } == 40)
    }

    static func testSMCDecoder() {
        let fixtures: [(String, [UInt8], Double?)] = [
            ("sp78", [0xFF, 0x80], -0.5), ("fp88", [0xFF, 0x80], 255.5),
            ("flt ", withUnsafeBytes(of: Float(42.5)) { Array($0) }, 42.5),
            ("flt ", withUnsafeBytes(of: Float.nan) { Array($0) }, nil),
            ("flt ", [0, 0], nil), ("sp78", [0], nil), ("ui16", [0, 1], nil)
        ]
        for (type, payload, expected) in fixtures {
            let code = type.utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            var result = 0.0
            let actual = MSDecodeSMC(code, payload, payload.count, &result) ? result : nil
            precondition(actual == expected, "\(type) \(payload)")
        }
    }
}
