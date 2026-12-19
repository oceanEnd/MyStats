import Foundation

@main enum SensorLifecycleProbe {
    static func main() async throws {
        let domain = "local.mystats.lifecycle.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(true, forKey: "powerEnabled") // Upgrade from the previous release.
        let store = MonitorStore(defaults: defaults, serve: false)
        precondition(defaults.object(forKey: "powerEnabled") == nil)
        try await Task.sleep(nanoseconds: 2_000_000_000)
        var a = store.nativeAudit()
        precondition(a.smcOpenAttempts == 0 && a.smcReads == 0)
        print("PASS obsolete preference removed; temperature disabled without sensor initialization")
        store.temperatureEnabled = true
        try await Task.sleep(nanoseconds: 12_000_000_000)
        a = store.nativeAudit()
        precondition(defaults.bool(forKey: "temperatureEnabled"))
        if a.smcOpens > 0 {
            precondition(a.smcReads > 0)
            print("PASS temperature enabled: native reads and persisted preference")
        } else {
            print("SKIP native reads: no supported SMC connection on this Mac")
        }
        store.temperatureEnabled = false
        let stopped = store.nativeAudit()
        try await Task.sleep(nanoseconds: 12_000_000_000)
        a = store.nativeAudit()
        precondition(a.smcOpenAttempts == stopped.smcOpenAttempts)
        precondition(a.smcReads == stopped.smcReads && a.smcOpens == a.smcCloses)
        precondition(!defaults.bool(forKey: "temperatureEnabled"))
        store.stop()
        let restarted = MonitorStore(defaults: defaults, serve: false)
        try await Task.sleep(nanoseconds: 2_000_000_000)
        precondition(!restarted.temperatureEnabled && restarted.nativeAudit().smcOpenAttempts == a.smcOpenAttempts)
        restarted.stop()
        print("PASS disabled temperature stops reads, closes connection, persists across restart")
    }
}
