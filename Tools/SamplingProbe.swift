import Foundation

@main enum SamplingProbe {
    static func main() throws {
        let monitor = SystemMonitor()
        _ = monitor.sampleCPU()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        for _ in 0..<5 {
            Thread.sleep(forTimeInterval: 2)
            let snapshot = SystemSnapshot(cpu: monitor.sampleCPU(), memory: monitor.sampleMemory())
            print(String(decoding: try encoder.encode(snapshot), as: UTF8.self))
        }
    }
}
