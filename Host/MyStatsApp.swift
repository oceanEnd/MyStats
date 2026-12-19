import SwiftUI

@main
struct MyStatsApp: App {
    @StateObject private var store = MonitorStore()

    var body: some Scene {
        MenuBarExtra("MyStats", systemImage: "chart.bar.xaxis") {
            VStack(alignment: .leading, spacing: 16) {
                SnapshotView(snapshot: store.snapshot)
                Divider()
                Toggle("Monitor CPU temperature", isOn: $store.temperatureEnabled)
                Text(store.status).font(.caption).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("CPU 2s · GPU and memory 5s · Temperature 10s")
                    Text("Right-click your desktop, choose Edit Widgets, then search for MyStats.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Button("Quit MyStats") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .padding(18)
            .frame(width: 380)
            .onAppear { store.setVisible(true) }
            .onDisappear { store.setVisible(false) }
        }
        .menuBarExtraStyle(.window)
    }
}
