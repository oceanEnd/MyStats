#!/bin/bash
# Compile the host's parsing code, then run exclusively on synthetic fixtures.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build/tools
swift=(xcrun swiftc -module-cache-path "$PWD/build/ModuleCache.noindex" Shared/SystemSnapshot.swift)

"${swift[@]}" Tools/SnapshotCompatibilityProbe.swift -o build/tools/model-probe
build/tools/model-probe

"${swift[@]}" Host/SystemMonitor.swift Tools/MemoryAccountingProbe.swift -o build/tools/memory-probe
build/tools/memory-probe --fixtures-only

xcrun clang -Wall -Wextra -c Host/SensorBridge.c -o build/tools/ModelBridge.o
"${swift[@]}" -import-objc-header Host/SensorBridge.h Host/SystemMonitor.swift \
    Host/GPUMonitor.swift Host/TemperatureMonitor.swift Tests/SamplingTests.swift \
    build/tools/ModelBridge.o -framework IOKit -o build/tools/sampling-tests
build/tools/sampling-tests
