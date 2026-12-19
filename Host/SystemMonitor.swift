import Darwin
import Foundation

/// Pure state machine for the four HOST_CPU_LOAD_INFO counters in Mach order.
struct CPUUsageHistory {
    typealias Ticks = (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)

    private var previous: Ticks?
    private var recent: [Double] = []

    mutating func observe(_ ticks: Ticks?, at date: Date) -> SystemSnapshot.CPUReading? {
        guard let ticks else {
            // A failed sample breaks the interval. Start a new window on recovery.
            previous = nil
            recent.removeAll(keepingCapacity: true)
            return nil
        }
        defer { previous = ticks }
        guard let previous else { return nil }

        // Each kernel counter wraps independently at 32 bits. Widen before summing.
        let busy = UInt64(ticks.user &- previous.user)
            + UInt64(ticks.system &- previous.system)
            + UInt64(ticks.nice &- previous.nice)
        let total = busy + UInt64(ticks.idle &- previous.idle)
        guard total > 0 else { return nil }

        let utilization = Double(busy) / Double(total)
        recent.append(utilization)
        if recent.count > 30 { recent.removeFirst() }
        let average = recent.reduce(0, +) / Double(recent.count)
        return .init(utilization: utilization, average: average, sampledAt: date)
    }
}

/// Called only on the serial sampling queue. No process enumeration or subprocesses.
final class SystemMonitor {
    private var history = CPUUsageHistory()
    private let host = mach_host_self()

    deinit { mach_port_deallocate(mach_task_self_, host) }

    func sampleCPU() -> SystemSnapshot.CPUReading? {
        var info = host_cpu_load_info()
        let capacity = MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        let complete = result == KERN_SUCCESS && count == capacity
        return history.observe(complete ? info.cpu_ticks : nil, at: Date())
    }

    func sampleMemory() -> SystemSnapshot.MemoryReading? {
        var info = vm_statistics64()
        let capacity = MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, Self.hasMemoryCounters(wordCount: count) else { return nil }
        let pageSize = UInt64(vm_kernel_page_size)
        let total = ProcessInfo.processInfo.physicalMemory
        guard pageSize > 0, total > 0 else { return nil }

        let used = Self.usedMemory(
            total: total, pageSize: pageSize, free: UInt64(info.free_count),
            speculative: UInt64(info.speculative_count), external: UInt64(info.external_page_count)
        )
        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        let swapResult = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0)
        let hasSwap = swapResult == 0 && swapSize == MemoryLayout<xsw_usage>.size

        var pressure: Int32 = 0
        var pressureSize = MemoryLayout<Int32>.size
        let pressureResult = sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &pressureSize, nil, 0)
        let hasPressure = pressureResult == 0 && pressureSize == MemoryLayout<Int32>.size

        return .init(
            total: total, used: used,
            swapUsed: hasSwap ? swap.xsu_used : nil,
            pressure: hasPressure ? Self.pressureLevel(pressure) : nil,
            sampledAt: Date()
        )
    }

    // Older kernels return a shorter revision than the build SDK. We only need
    // fields up to and including external_page_count (revision 1).
    static func hasMemoryCounters(wordCount: mach_msg_type_number_t) -> Bool {
        guard let offset = MemoryLayout<vm_statistics64>.offset(of: \.external_page_count) else { return false }
        return Int(wordCount) * MemoryLayout<integer_t>.size >= offset + MemoryLayout<natural_t>.size
    }

    static func pressureLevel(_ rawValue: Int32) -> SystemSnapshot.Pressure? {
        guard rawValue > 0 else { return nil }
        let flags = DispatchSource.MemoryPressureEvent(rawValue: UInt(rawValue))
        if flags.contains(.critical) { return .critical }
        if flags.contains(.warning) { return .warning }
        return flags == .normal ? .normal : nil
    }

    // Approximate Activity Monitor's "Memory Used" from physical capacity, including
    // reserved memory. XNU free_count includes speculative pages. File-backed cache
    // is deducted once, without also subtracting purgeable pages.
    static func usedMemory(total: UInt64, pageSize: UInt64, free: UInt64, speculative: UInt64, external: UInt64) -> UInt64 {
        let freePages = free > speculative ? free - speculative : 0
        // Saturate each subtraction. Inconsistent counters must never underflow.
        let freeBytes = freePages.multipliedReportingOverflow(by: pageSize)
        let cacheBytes = external.multipliedReportingOverflow(by: pageSize)
        let remaining = total - min(total, freeBytes.overflow ? total : freeBytes.partialValue)
        return remaining - min(remaining, cacheBytes.overflow ? remaining : cacheBytes.partialValue)
    }
}
