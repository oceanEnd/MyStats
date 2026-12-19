import SwiftUI
import WidgetKit

struct SnapshotEntry: TimelineEntry {
    var date = Date()
    var snapshot = SystemSnapshot()
    var cached = false
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry() }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        Task {
            let live = await WidgetSnapshotClient.fetch()
            let value = live ?? WidgetSnapshotClient.cached() ?? SystemSnapshot()
            completion(SnapshotEntry(snapshot: value, cached: live == nil && value.latestDate != nil))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        getSnapshot(in: context) { entry in
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(30))))
        }
    }
}

@main struct MyStatsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MyStatsSnapshot", provider: SnapshotProvider()) { entry in
            SnapshotView(snapshot: entry.snapshot, cached: entry.cached, expanded: true)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("CPU, GPU and memory")
        .description("See CPU, GPU and memory usage, swap, and optional CPU temperature.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
