#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build/tools
xcrun clang -c Host/SensorBridge.c -o build/tools/SensorBridge.o
xcrun swiftc -O -module-cache-path "$PWD/build/ModuleCache.noindex" -import-objc-header Host/SensorBridge.h Shared/SystemSnapshot.swift Host/SystemMonitor.swift Host/GPUMonitor.swift Host/TemperatureMonitor.swift Host/MonitorStore.swift Host/LocalSnapshotServer.swift Tools/SensorLifecycleProbe.swift build/tools/SensorBridge.o -framework IOKit -o build/tools/sensor-lifecycle
build/tools/sensor-lifecycle
