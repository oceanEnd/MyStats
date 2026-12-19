import Foundation
import IOKit

/// Read aggregate GPU usage. Invalidate the cached driver on sleep or a GPU switch.
final class GPUMonitor {
    private var service: io_service_t = 0
    deinit { invalidate() }

    private func invalidate() {
        if service != 0 { IOObjectRelease(service) }
        service = 0
    }

    func sample() -> SystemSnapshot.GPUReading? {
        if service == 0 {
            service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        }
        guard service != 0 else { return nil }
        let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, nil, 0)?
            .takeRetainedValue() as? [String: Any]
        guard let value = Self.utilization(from: stats?["Device Utilization %"]) else {
            invalidate()
            return nil
        }
        return .init(utilization: value, sampledAt: Date())
    }

    static func utilization(from value: Any?) -> Double? {
        // Booleans bridge to NSNumber too. They are not driver percentages.
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let percent = number.doubleValue
        return (0...100).contains(percent) ? percent / 100 : nil
    }
}
