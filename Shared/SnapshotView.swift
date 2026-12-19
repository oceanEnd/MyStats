import SwiftUI
import WidgetKit

struct SnapshotView: View {
    let snapshot: SystemSnapshot
    var cached = false
    var expanded = false
    var small: Bool?  // Previews can override the WidgetKit family.
    @Environment(\.widgetFamily) private var family
    @Environment(\.locale) private var locale
    private var compact: Bool { small ?? (expanded && family == .systemSmall) }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    private func gibibytes(_ bytes: UInt64, digits: Int = 1) -> String {
        (Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    private var pressure: (color: Color, label: LocalizedStringKey) {
        switch snapshot.memory?.pressure {
        case .normal: return (.green, "Memory pressure is normal")
        case .warning: return (.orange, "Memory pressure is elevated")
        case .critical: return (.red, "Memory pressure is critical")
        case nil: return (.secondary, "Memory pressure unavailable")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            heading
            if expanded { Spacer(minLength: 0) }
            HStack(alignment: .top, spacing: 12) {
                metric("CPU", value: snapshot.cpu?.utilization, color: .blue)
                metric("GPU", value: snapshot.gpu?.utilization, color: .purple)
                if !compact { memory }
            }
            if compact {
                Spacer(minLength: 0)
                memory
            }
            if expanded { Spacer(minLength: 0) }
            footer
        }
        .accessibilityElement(children: .contain)
    }

    private var heading: some View {
        HStack(spacing: compact ? 3 : 6) {
            if compact {
                Text("MyStats").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            } else {
                Label("MyStats", systemImage: "chart.bar.xaxis").font(.caption.weight(.semibold))
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                if let date = snapshot.latestDate {
                    if cached && compact { Image(systemName: "clock.arrow.circlepath").accessibilityLabel("Cached") }
                    else if cached { Text("Cached") }
                    Text(date, format: .dateTime.hour().minute())
                } else {
                    expanded ? Text("Open MyStats") : Text("Waiting for data")
                }
            }
            .font(compact ? .system(size: 9) : .caption2)
            .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        }
    }

    private func metric(_ title: String, value: Double?, color: Color) -> some View {
        let reading = value.map { Text(percent($0)) }
        return VStack(alignment: .leading, spacing: compact ? 3 : 5) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).frame(height: 12)
            (reading ?? Text("—")).font(.system(size: compact ? 26 : 32, weight: .semibold, design: .rounded))
                .monospacedDigit().minimumScaleFactor(0.65).frame(height: compact ? 28 : 36)
            bar(value, color: color)
        }
        .frame(maxWidth: compact ? .infinity : 76, alignment: .leading)
        .reading(Text(title), reading)
    }

    private var memory: some View {
        let used = snapshot.memory.map { gibibytes($0.used) } ?? "—"
        let total = snapshot.memory.map { gibibytes($0.total, digits: 0) } ?? "—"
        let fraction = snapshot.memory.map { percent($0.fraction) }
        let capacity = "\(used) / \(total) GiB"
        return VStack(alignment: .leading, spacing: compact ? 4 : 5) {
            if compact {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(used).font(.system(size: 23, weight: .semibold, design: .rounded))
                    Text(verbatim: "/ \(total) GiB").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .minimumScaleFactor(0.7)
            } else {
                HStack {
                    Text("MEMORY").fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Text(fraction ?? "—")
                }
                .font(.system(size: 10)).foregroundStyle(.secondary).frame(height: 12)
                Text(capacity).font(.system(size: 24, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.6).frame(height: 36)
            }
            bar(snapshot.memory?.fraction, color: pressure.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading).monospacedDigit()
        .reading(Text("Memory"), fraction.map { Text("\(capacity), \($0), \(Text(pressure.label))") })
    }

    private var footer: some View {
        HStack(spacing: compact ? 4 : 5) {
            if snapshot.temperatureEnabled == true {
                let temperature = snapshot.temperature?.cpuCelsius.map { Text(String(format: "%.0f°C", $0)) }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: compact ? 9 : 13, weight: .medium)).foregroundStyle(.orange)
                    (temperature ?? Text("—"))
                        .font(.system(size: compact ? 14 : 20, weight: .semibold, design: .rounded))
                }
                .reading(Text("CPU temperature"), temperature)
            }
            Spacer(minLength: 0)
            let swap = snapshot.memory?.swapUsed.map { Text(gibibytes($0) + " GiB") }
            HStack(spacing: 3) {
                Text("Swap")
                swap ?? Text("—")
            }
            .reading(Text("Swap"), swap)
        }
        .font(.system(size: compact ? 9 : 10)).foregroundStyle(.secondary)
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
    }

    private func bar(_ value: Double?, color: Color) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width * min(max(value ?? 0, 0), 1)
            Capsule().fill(color).frame(width: width)
        }
        .background(color.opacity(0.15), in: Capsule())
        .frame(height: 5).accessibilityHidden(true)
    }
}

private extension View {
    func reading(_ label: Text, _ value: Text?) -> some View {
        lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label).accessibilityValue(value ?? Text("Unavailable"))
    }
}
