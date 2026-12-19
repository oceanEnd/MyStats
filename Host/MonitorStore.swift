import Foundation
import Combine
import WidgetKit

final class MonitorStore: ObservableObject {
    @Published var temperatureEnabled = false {
        didSet {
            guard oldValue != temperatureEnabled else { return }
            defaults.set(temperatureEnabled, forKey: "temperatureEnabled")
            configureTemperature()
            requestWidgetReload()
        }
    }
    private var temperatureMonitor: TemperatureMonitor?
    private var temperatureTimer: DispatchSourceTimer?
    @Published private(set) var snapshot = SystemSnapshot()
    @Published private(set) var status = String(localized: "Starting the local service…")
    private let queue = DispatchQueue(label: "local.mystats.sampling", qos: .utility)
    private let monitor = SystemMonitor()
    private let gpuMonitor = GPUMonitor()
    private let server: LocalSnapshotServer
    private var timers: [DispatchSourceTimer] = []
    private var visible = false // Accessed only on queue.

    private let defaults: UserDefaults
    private let servesWidgets: Bool
    private var pendingWidgetReload: DispatchWorkItem?

    // Startup/settings events only. Allow CPU to obtain a delta first;
    // coalesce quick toggle changes without tying refresh to sampling timers.
    private func requestWidgetReload() {
        guard servesWidgets else { return }
        pendingWidgetReload?.cancel()
        let work = DispatchWorkItem { WidgetCenter.shared.reloadTimelines(ofKind: "MyStatsSnapshot") }
        pendingWidgetReload = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    init(defaults: UserDefaults = .standard, serve: Bool = true) {
        self.defaults = defaults
        servesWidgets = serve
        server = LocalSnapshotServer(queue: queue)
        _temperatureEnabled = Published(initialValue: defaults.bool(forKey: "temperatureEnabled"))
        defaults.removeObject(forKey: "powerEnabled") // Remove the obsolete preference.
        server.onStatus = { [weak self] status in
            DispatchQueue.main.async { [weak self] in self?.status = status }
        }
        configureTemperature()
        requestWidgetReload()
        queue.async { [self] in
            if serve { server.start() }
            _ = monitor.sampleCPU()
            sampleMemoryAndGPU()
            addTimer(seconds: 2) { [weak self] in
                guard let self else { return }
                self.server.snapshot.cpu = self.monitor.sampleCPU()
                self.publishIfVisible()
            }
            addTimer(seconds: 5) { [weak self] in self?.sampleMemoryAndGPU() }
        }
    }

    // Both metrics share a cadence. Publish once and clear unavailable fields so a
    // fresh CPU timestamp cannot make an old memory measurement appear current.
    private func sampleMemoryAndGPU() {
        server.snapshot.memory = monitor.sampleMemory()
        server.snapshot.gpu = gpuMonitor.sample()
        publishIfVisible()
    }

    private func stopTemperature() {
        temperatureTimer?.cancel()
        temperatureTimer = nil
        temperatureMonitor = nil
        server.snapshot.temperature = nil
    }

    private func configureTemperature() {
        let enabled = temperatureEnabled
        queue.async { [self] in
            stopTemperature()
            server.snapshot.temperatureEnabled = enabled
            if enabled {
                temperatureMonitor = TemperatureMonitor()
                server.snapshot.temperature = temperatureMonitor?.sample()
                let timer = DispatchSource.makeTimerSource(queue: queue)
                timer.schedule(deadline: .now() + 10, repeating: 10, leeway: .seconds(1))
                timer.setEventHandler { [weak self] in
                    guard let self else { return }
                    self.server.snapshot.temperature = self.temperatureMonitor?.sample()
                    self.publishIfVisible()
                }
                temperatureTimer = timer
                timer.resume()
            }
            publishIfVisible()
        }
    }

    func nativeAudit() -> MSSensorAudit { queue.sync { MSGetSensorAudit() } }

    func stop() {
        pendingWidgetReload?.cancel()
        queue.sync {
            server.stop()
            timers.forEach { $0.cancel() }
            timers.removeAll()
            stopTemperature()
        }
    }

    func setVisible(_ visible: Bool) {
        queue.async { [self] in
            self.visible = visible
            publishIfVisible()
        }
    }

    private func publishIfVisible() {
        guard visible else { return }
        let value = server.snapshot
        DispatchQueue.main.async { [weak self] in self?.snapshot = value }
    }

    private func addTimer(seconds: Int, handler: @escaping () -> Void) {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(seconds), repeating: .seconds(seconds), leeway: .milliseconds(250))
        timer.setEventHandler(handler: handler)
        timers.append(timer)
        timer.resume()
    }
}
