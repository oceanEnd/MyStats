import Foundation
import IOKit

/// Reads the driver's aggregate busy percentage, never a sum of renderer/tiler counters.
final class GPUMonitor {
    private var service: io_service_t = 0

    deinit { releaseService() }

    private func releaseService() {
        guard service != 0 else { return }
        IOObjectRelease(service)
        service = 0
    }

    func sample() -> SystemSnapshot.GPUReading? {
        if service == 0 {
            service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        }
        guard service != 0 else { return nil }
        let property = IORegistryEntryCreateCFProperty(
            service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
        )
        guard let stats = property?.takeRetainedValue() as? [String: Any],
              let utilization = Self.utilization(from: stats["Device Utilization %"]) else {
            // A driver can disappear across sleep or GPU switching. Rebind on the next tick.
            releaseService()
            return nil
        }
        return .init(utilization: utilization, sampledAt: Date())
    }

    static func utilization(from value: Any?) -> Double? {
        // Booleans bridge to NSNumber too. They are not driver percentages.
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let percent = number.doubleValue
        guard percent.isFinite, (0...100).contains(percent) else { return nil }
        return percent / 100
    }
}
