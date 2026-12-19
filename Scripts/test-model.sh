#!/bin/bash
# Compile the host's parsing code, then run exclusively on synthetic fixtures.
source "$(dirname "$0")/common.sh" || exit 1
mkdir -p build/tools

"${swift[@]}" Tools/SnapshotCompatibilityProbe.swift -o build/tools/model-probe
build/tools/model-probe

"${swift[@]}" Host/SystemMonitor.swift Tools/MemoryAccountingProbe.swift -o build/tools/memory-probe
build/tools/memory-probe --fixtures-only

xcrun clang -Wall -Wextra -c Host/SensorBridge.c -o build/tools/ModelBridge.o
"${swift[@]}" "${sensors[@]}" Tests/SamplingTests.swift build/tools/ModelBridge.o \
    -framework IOKit -o build/tools/sampling-tests
build/tools/sampling-tests
