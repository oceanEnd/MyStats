import SwiftUI

struct SnapshotView: View {
    let snapshot: SystemSnapshot
    var cached = false
    var expanded = false
    var small = false

    @Environment(\.locale) private var locale

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    private func gibibytes(_ bytes: UInt64, digits: Int = 1) -> String {
        let value = Double(bytes) / 1_073_741_824
        return value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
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
        VStack(alignment: .leading, spacing: small ? 4 : 6) {
            heading
            if expanded { Spacer(minLength: 0) }
            HStack(alignment: .top, spacing: 12) {
                metric("CPU", value: snapshot.cpu?.utilization, color: .blue)
                metric("GPU", value: snapshot.gpu?.utilization, color: .purple)
                if !small { memory }
            }
            if small {
                Spacer(minLength: 0)
                memory
            }
            if expanded { Spacer(minLength: 0) }
            footer
        }
        .accessibilityElement(children: .contain)
    }

    private var heading: some View {
        HStack(spacing: small ? 3 : 6) {
            if small {
                Text("MyStats").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            } else {
                Label("MyStats", systemImage: "chart.bar.xaxis").font(.caption.weight(.semibold))
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                if let date = snapshot.latestDate {
                    if cached {
                        if small {
                            Image(systemName: "clock.arrow.circlepath").accessibilityLabel("Cached")
                        } else {
                            Text("Cached")
                        }
                    }
                    Text(date, format: .dateTime.hour().minute())
                } else if expanded {
                    Text("Open MyStats")
                } else {
                    Text("Waiting for data")
                }
            }
            .font(small ? .system(size: 9) : .caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
    }

    private func metric(_ title: String, value: Double?, color: Color) -> some View {
        let reading = value.map(percent)
        return VStack(alignment: .leading, spacing: small ? 3 : 5) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(height: 12)
            Text(reading ?? "—")
                .font(.system(size: small ? 26 : 32, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(height: small ? 28 : 36)
            UsageBar(value: value ?? 0, color: color)
        }
        .frame(maxWidth: small ? .infinity : 76, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(reading.map { Text($0) } ?? Text("Unavailable"))
    }

    private var memory: some View {
        let used = snapshot.memory.map { gibibytes($0.used) } ?? "—"
        let total = snapshot.memory.map { gibibytes($0.total, digits: 0) } ?? "—"
        let fraction = snapshot.memory.map { percent($0.fraction) }
        let capacity = "\(used) / \(total) GiB"
        return VStack(alignment: .leading, spacing: small ? 4 : 5) {
            if small {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(used).font(.system(size: 23, weight: .semibold, design: .rounded))
                    Text(verbatim: "/ \(total) GiB").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .minimumScaleFactor(0.7)
            } else {
                HStack {
                    Text("MEMORY").font(.system(size: 10, weight: .semibold))
                    Spacer(minLength: 0)
                    Text(fraction ?? "—").font(.system(size: 10))
                }
                .foregroundStyle(.secondary)
                .frame(height: 12)
                Text(capacity)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .frame(height: 36)
            }
            UsageBar(value: snapshot.memory?.fraction ?? 0, color: pressure.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .monospacedDigit()
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memory")
        .accessibilityValue(fraction.map { Text("\(capacity), \($0), \(Text(pressure.label))") } ?? Text("Unavailable"))
    }

    private var footer: some View {
        HStack(spacing: small ? 4 : 5) {
            if snapshot.temperatureEnabled == true {
                let temperature = snapshot.temperature?.cpuCelsius.map { String(format: "%.0f°C", $0) }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: small ? 9 : 13, weight: .medium))
                        .foregroundStyle(.orange)
                    Text(temperature ?? "—")
                        .font(.system(size: small ? 14 : 20, weight: .semibold, design: .rounded))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("CPU temperature")
                .accessibilityValue(temperature.map { Text($0) } ?? Text("Unavailable"))
            }
            Spacer(minLength: 0)
            let swap = snapshot.memory?.swapUsed.map { gibibytes($0) + " GiB" }
            HStack(spacing: 3) {
                Text("Swap")
                Text(swap ?? "—")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Swap")
            .accessibilityValue(swap.map { Text($0) } ?? Text("Unavailable"))
        }
        .font(.system(size: small ? 9 : 10))
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

private struct UsageBar: View {
    let value: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.15))
                Capsule().fill(color).frame(width: geometry.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}
