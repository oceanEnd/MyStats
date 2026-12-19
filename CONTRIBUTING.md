# Contributing to MyStats

Start with `./Scripts/verify.sh`. The default suite uses synthetic readings and temporary loopback ports. It needs a full Xcode installation, XcodeGen and Python 3. The generated project, build products and diagnostics stay local.

| Change | Where to work | Focused check |
| --- | --- | --- |
| CPU ticks, memory or SMC decoding | `Host/` and `Shared/SystemSnapshot.swift` | `./Scripts/test-model.sh` |
| Local HTTP or widget cache | `Host/LocalSnapshotServer.swift` and `Widget/WidgetSnapshotClient.swift` | `./Scripts/test-bridge.sh` |
| Layout or translations | `Shared/SnapshotView.swift` and both language folders | `./Scripts/preview.sh` |
| Icon | `Tools/RenderIcon.swift` | `xcrun swift Tools/RenderIcon.swift` |

Keep the snapshot compatible with v1 caches or provide a migration test. Add a fixture for missing data as well as the normal case. For sensor keys, cite the source and check the terms before including them.

On a test Mac, `./Scripts/test-sensors.sh` checks that polling stops and the SMC connection closes. Unsupported hardware can skip native reads. To exercise the installed host, run `./Scripts/check.sh` while MyStats is active. Check both widget sizes, light and dark appearances, and the cached state after quitting the app.

Include the macOS version, chip family, steps and expected reading in a bug report. Use synthetic examples for screenshots. Keep raw snapshots and profiling logs private.
