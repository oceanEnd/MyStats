#!/bin/bash
source "$(dirname "$0")/common.sh" || exit 1
mkdir -p build/tools
xcrun clang -c Host/SensorBridge.c -o build/tools/SensorBridge.o
"${swift[@]}" -O "${sensors[@]}" Host/MonitorStore.swift Host/LocalSnapshotServer.swift \
    Tools/SensorLifecycleProbe.swift build/tools/SensorBridge.o -framework IOKit -o build/tools/sensor-lifecycle
build/tools/sensor-lifecycle
