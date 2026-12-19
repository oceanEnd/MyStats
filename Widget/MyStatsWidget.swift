import SwiftUI
import WidgetKit

struct SnapshotEntry: TimelineEntry {
    var date: Date
    var snapshot: SystemSnapshot
    var cached: Bool
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: SystemSnapshot(), cached: false)
    }

    private func load() async -> SnapshotEntry {
        if let fresh = await WidgetSnapshotClient.fetch() {
            return SnapshotEntry(date: Date(), snapshot: fresh, cached: false)
        }
        if let saved = WidgetSnapshotClient.cached(), saved.latestDate != nil {
            return SnapshotEntry(date: Date(), snapshot: saved, cached: true)
        }
        return SnapshotEntry(date: Date(), snapshot: SystemSnapshot(), cached: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        Task { completion(await load()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        Task {
            let entry = await load()
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(30))))
        }
    }
}

@main
struct MyStatsWidget: Widget {
    let kind = "MyStatsSnapshot"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            SnapshotWidgetView(entry: entry)
        }
        .configurationDisplayName("CPU, GPU and memory")
        .description("See CPU, GPU and memory usage, swap, and optional CPU temperature.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct SnapshotWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        SnapshotView(snapshot: entry.snapshot, cached: entry.cached, expanded: true, small: family == .systemSmall)
            .containerBackground(.background, for: .widget)
    }
}
