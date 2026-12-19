import Foundation

@main enum MemoryAccountingProbe {
    static func main() {
        precondition(!SystemMonitor.hasMemoryCounters(wordCount: 0))
        // HOST_VM_INFO64 revision 1 carries all counters we need in 38 words.
        precondition(SystemMonitor.hasMemoryCounters(wordCount: 38))
        precondition(SystemMonitor.pressureLevel(1) == .normal)
        precondition(SystemMonitor.pressureLevel(2) == .warning)
        precondition(SystemMonitor.pressureLevel(6) == .critical)
        precondition(SystemMonitor.pressureLevel(0) == nil)
        precondition(SystemMonitor.pressureLevel(-1) == nil)
        precondition(SystemMonitor.pressureLevel(8) == nil)
        precondition(SystemMonitor.usedMemory(total: 1000, pageSize: 10, free: 20, speculative: 5, external: 10) == 750)
        precondition(SystemMonitor.usedMemory(total: 1000, pageSize: 10, free: 2, speculative: 5, external: 10) == 900)
        precondition(SystemMonitor.usedMemory(total: 1000, pageSize: 10, free: 200, speculative: 0, external: 10) == 0)
        precondition(SystemMonitor.usedMemory(total: 1000, pageSize: 10, free: 0, speculative: 0, external: UInt64.max) == 0)
        precondition(SystemMonitor.usedMemory(total: 1000, pageSize: 10, free: UInt64.max, speculative: 0, external: 0) == 0)
        print("PASS memory accounting, truncated statistics, pressure flags and arithmetic bounds")
        guard !CommandLine.arguments.contains("--fixtures-only") else { return }
        guard let value = SystemMonitor().sampleMemory() else { fatalError("Native sampling failed") }
        let gib = 1_073_741_824.0
        let swap = value.swapUsed.map { String(Double($0) / gib) } ?? "unavailable"
        print("used GiB=\(Double(value.used)/gib), total GiB=\(Double(value.total)/gib), swap GiB=\(swap)")
    }
}
