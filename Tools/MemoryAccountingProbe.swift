import Foundation

@main enum MemoryAccountingProbe {
    static func main() {
        precondition(!SystemMonitor.hasMemoryCounters(wordCount: 0))
        // HOST_VM_INFO64 revision 1 carries all counters we need in 38 words.
        precondition(SystemMonitor.hasMemoryCounters(wordCount: 38))
        precondition([1, 2, 6].map(SystemMonitor.pressureLevel) == [.normal, .warning, .critical])
        precondition([0, -1, 8].allSatisfy { SystemMonitor.pressureLevel($0) == nil })
        let cases: [(free: UInt64, speculative: UInt64, external: UInt64, expectedBytes: UInt64)] = [
            (20, 5, 10, 750), (2, 5, 10, 900), (200, 0, 10, 0), (0, 0, .max, 0), (.max, 0, 0, 0)
        ]
        for pages in cases {
            let used = SystemMonitor.usedMemory(total: 1000, pageSize: 10, free: pages.free,
                                                speculative: pages.speculative, external: pages.external)
            precondition(used == pages.expectedBytes, "Memory accounting failed for \(pages)")
        }
        print("PASS memory accounting, truncated statistics, pressure flags and arithmetic bounds")
        guard !CommandLine.arguments.contains("--fixtures-only") else { return }
        guard let value = SystemMonitor().sampleMemory() else { fatalError("Native sampling failed") }
        let gib = 1_073_741_824.0
        let swap = value.swapUsed.map { String(Double($0) / gib) } ?? "unavailable"
        print("used GiB=\(Double(value.used)/gib), total GiB=\(Double(value.total)/gib), swap GiB=\(swap)")
    }
}
