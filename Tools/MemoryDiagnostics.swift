import Darwin
import Foundation

@main enum MemoryDiagnostics {
    static func main() {
        var info = vm_statistics64()
        let capacity = MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, let sample = SystemMonitor().sampleMemory() else {
            print("Memory counters unavailable")
            exit(EXIT_FAILURE)
        }
        print("Page size", vm_kernel_page_size)
        dump(info)
        print("Snapshot", sample)
    }
}
