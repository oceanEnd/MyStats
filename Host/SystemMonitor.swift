import Darwin
import Foundation

/// Pure state machine for the four HOST_CPU_LOAD_INFO counters in Mach order.
struct CPUUsageHistory {
    typealias Ticks = (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)
    private var previous: Ticks?
    private var recent: [Double] = []

    mutating func observe(_ ticks: Ticks?, at date: Date) -> SystemSnapshot.CPUReading? {
        defer { previous = ticks }
        guard let ticks, let previous else {
            recent.removeAll(keepingCapacity: true) // A failed sample breaks the interval.
            return nil
        }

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

    // Mach reports its result length in integer_t words. A failed call has no valid words.
    private func read<T>(_ info: inout T, using call: (host_info_t, UnsafeMutablePointer<UInt32>) -> kern_return_t) -> UInt32 {
        let capacity = MemoryLayout<T>.size / MemoryLayout<integer_t>.size
        var count = UInt32(capacity)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) { call($0, &count) }
        }
        return status == KERN_SUCCESS ? count : 0
    }

    private func sysctlValue<T>(_ name: String, _ initial: T) -> T? {
        var value = initial
        var size = MemoryLayout<T>.size
        let status = withUnsafeMutablePointer(to: &value) { sysctlbyname(name, $0, &size, nil, 0) }
        return status == 0 && size == MemoryLayout<T>.size ? value : nil
    }

    func sampleCPU() -> SystemSnapshot.CPUReading? {
        var info = host_cpu_load_info()
        let count = read(&info) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, $1) }
        return history.observe(count == CPU_STATE_MAX ? info.cpu_ticks : nil, at: Date())
    }

    func memoryStatistics() -> vm_statistics64? {
        var info = vm_statistics64()
        let count = read(&info) { host_statistics64(host, HOST_VM_INFO64, $0, $1) }
        return Self.hasMemoryCounters(wordCount: count) ? info : nil
    }

    func sampleMemory() -> SystemSnapshot.MemoryReading? {
        let pageSize = UInt64(vm_kernel_page_size)
        let total = ProcessInfo.processInfo.physicalMemory
        guard let info = memoryStatistics(), pageSize > 0, total > 0 else { return nil }
        let used = Self.usedMemory(total: total, pageSize: pageSize, free: UInt64(info.free_count),
            speculative: UInt64(info.speculative_count), external: UInt64(info.external_page_count))
        let pressure = sysctlValue("kern.memorystatus_vm_pressure_level", Int32(0)).flatMap(Self.pressureLevel)
        return .init(total: total, used: used, swapUsed: sysctlValue("vm.swapusage", xsw_usage())?.xsu_used,
                     pressure: pressure, sampledAt: Date())
    }

    // Older kernels can return a shorter revision. Require fields through external_page_count.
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

    // XNU free_count includes speculative pages. Deduct file-backed cache only once.
    static func usedMemory(total: UInt64, pageSize: UInt64, free: UInt64, speculative: UInt64, external: UInt64) -> UInt64 {
        guard pageSize > 0 else { return total }
        let available = free - min(free, speculative)
        let pages = total / pageSize
        // Check both counts before adding and scaling, even if kernel counters disagree.
        guard available <= pages, external <= pages - available else { return 0 }
        return total - (available + external) * pageSize
    }
}
