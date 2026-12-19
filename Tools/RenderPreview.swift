import AppKit
import SwiftUI

@main enum RenderPreview {
    // Synthetic examples only. The README renderer never invokes the sampler.
    static func example(dark: Bool) -> SystemSnapshot {
        // 09:41 and 21:41 UTC on 2 May 2025
        let date = Date(timeIntervalSince1970: 1_746_178_860 + (dark ? 43_200 : 0))
        let gib: UInt64 = 1 << 30
        let cpu = dark ? 0.71 : 0.34
        return SystemSnapshot(
            cpu: .init(utilization: cpu, average: cpu, sampledAt: date),
            memory: .init(total: 32 * gib, used: (dark ? 262 : 186) * gib / 10,
                          swapUsed: (dark ? 12 : 4) * gib / 10, pressure: dark ? .warning : .normal,
                          sampledAt: date),
            gpu: .init(utilization: dark ? 0.44 : 0.62, sampledAt: date),
            temperatureEnabled: true,
            temperature: .init(cpuCelsius: dark ? 68 : 54, sampledAt: date)
        )
    }

    @MainActor static func panel(_ snapshot: SystemSnapshot, dark: Bool, small: Bool = false) -> some View {
        SnapshotView(snapshot: snapshot, expanded: true, small: small)
            .padding(16)
            .frame(width: small ? 170 : 360, height: 170)
            .background(dark ? Color(white: 0.12) : .white)
            .environment(\.colorScheme, dark ? .dark : .light)
    }

    @MainActor static func write(_ view: some View, to path: String) throws {
        let renderer = ImageRenderer(content: view.environment(\.locale, Locale.current))
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: url, options: .atomic)
    }

    @MainActor static func main() {
        do {
            try render()
        } catch {
            FileHandle.standardError.write(Data("Preview failed: \(error.localizedDescription)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }

    @MainActor static func render() throws {
        let args = CommandLine.arguments.dropFirst().prefix { $0 != "-AppleLanguages" }
        // Keep custom JSON previews separate so they cannot end up in the README.
        let custom = try args.first.map { path in
            try JSONDecoder().decode(SystemSnapshot.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        }
        if let custom, !custom.isValid { throw CocoaError(.coderInvalidValue) }
        let suffix = args.dropFirst().first.map { "-" + URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        for dark in [false, true] {
            for small in [false, true] {
                let name = "preview-\(dark ? "dark" : "light")\(suffix)\(small ? "-small" : "").png"
                try write(panel(custom ?? example(dark: dark), dark: dark, small: small), to: "build/\(name)")
            }
        }
        guard custom == nil else { return }
        let preview = HStack(spacing: 24) {
            ForEach([false, true], id: \.self) { dark in
                panel(example(dark: dark), dark: dark)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.16), radius: 16, y: 10)
                    .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
            }
        }
        .padding(52)
        .background {
            Ellipse().fill(.white.opacity(0.28))
                .frame(width: 920, height: 410).rotationEffect(.degrees(-22)).offset(x: -170, y: -140)
        }
        .background {
            Ellipse().fill(.indigo.opacity(0.16))
                .frame(width: 1000, height: 390).rotationEffect(.degrees(-16)).offset(x: 260, y: 160)
        }
        .background(LinearGradient(colors: [Color(red: 0.66, green: 0.84, blue: 1),
                                            Color(red: 0.79, green: 0.73, blue: 0.98)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipped()
        try write(preview, to: "docs/images/preview.png")
        print("Rendered docs/images/preview.png and four widget previews in build/ using sample data.")
    }
}
