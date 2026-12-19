import Darwin
import Foundation

@main enum MemoryDiagnostics {
    static func main() {
        let monitor = SystemMonitor()
        guard let info = monitor.memoryStatistics(), let sample = monitor.sampleMemory() else {
            print("Memory counters unavailable")
            exit(EXIT_FAILURE)
        }
        print("Page size", vm_kernel_page_size)
        dump(info)
        print("Snapshot", sample)
    }
}
