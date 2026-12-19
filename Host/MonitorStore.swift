import Combine
import Foundation
import WidgetKit

final class MonitorStore: ObservableObject {
    @Published private(set) var snapshot = SystemSnapshot()
    @Published private(set) var status = String(localized: "Starting the local service…")
    @Published var temperatureEnabled: Bool

    private var preference, temperatureSampling, widgetReload: AnyCancellable?
    private let queue = DispatchQueue(label: "local.mystats.sampling", qos: .utility)
    private let server: LocalSnapshotServer
    private let monitor = SystemMonitor()
    private let gpu = GPUMonitor()
    private var thermometer: TemperatureMonitor?
    private var visible = false { didSet { publishIfVisible() } } // Sampling queue only.
    private enum Metric: TimeInterval { case cpu = 2, memoryAndGPU = 5, temperature = 10 }
    private var timers: [Metric: DispatchSourceTimer] = [:]

    init(defaults: UserDefaults = .standard, serve: Bool = true) {
        temperatureEnabled = defaults.bool(forKey: "temperatureEnabled")
        defaults.removeObject(forKey: "powerEnabled") // Obsolete preference.
        server = LocalSnapshotServer(queue: queue)

        let changes = $temperatureEnabled.removeDuplicates()
        preference = changes.dropFirst().sink { defaults.set($0, forKey: "temperatureEnabled") }
        temperatureSampling = changes.receive(on: queue).sink { [weak self] enabled in
            guard let self else { return }
            thermometer = enabled ? TemperatureMonitor() : nil
            server.snapshot.temperatureEnabled = enabled
            schedule(.temperature, repeating: enabled) { $0.server.snapshot.temperature = $0.thermometer?.sample() }
        }
        if serve {
            server.onStatus = { [weak self] status in
                DispatchQueue.main.async { [weak self] in self?.status = status }
            }
            // Debounce startup and settings changes, giving CPU time for a delta.
            widgetReload = changes
                .debounce(for: .seconds(6), scheduler: DispatchQueue.main)
                .sink { _ in WidgetCenter.shared.reloadTimelines(ofKind: "MyStatsSnapshot") }
        }
        queue.async { [self] in
            if serve { server.start() }
            schedule(.cpu) { $0.server.snapshot.cpu = $0.monitor.sampleCPU() }
            schedule(.memoryAndGPU) { store in
                store.server.snapshot.memory = store.monitor.sampleMemory()
                store.server.snapshot.gpu = store.gpu.sample()
            }
        }
    }

    // Always sample once, even when disabling a metric, so old readings are cleared.
    private func schedule(_ metric: Metric, repeating: Bool = true, sample: @escaping (MonitorStore) -> Void) {
        timers.removeValue(forKey: metric)?.cancel()
        let tick = { [weak self] in
            guard let self else { return }
            sample(self)
            self.publishIfVisible()
        }
        tick()
        guard repeating else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let leeway: DispatchTimeInterval = metric == .temperature ? .seconds(1) : .milliseconds(250)
        timer.schedule(deadline: .now() + metric.rawValue, repeating: metric.rawValue, leeway: leeway)
        timer.setEventHandler(handler: tick)
        timers[metric] = timer
        timer.resume()
    }

    func nativeAudit() -> MSSensorAudit { queue.sync { MSGetSensorAudit() } }

    func stop() {
        preference?.cancel()
        temperatureSampling?.cancel()
        widgetReload?.cancel()
        queue.sync {
            server.stop()
            timers.values.forEach { $0.cancel() }
            timers.removeAll()
            thermometer = nil
            server.snapshot.temperature = nil
        }
    }

    func setVisible(_ visible: Bool) {
        queue.async { [self] in self.visible = visible }
    }

    private func publishIfVisible() {
        guard visible else { return }
        DispatchQueue.main.async { [weak self, value = server.snapshot] in self?.snapshot = value }
    }
}
