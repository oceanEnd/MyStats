#!/bin/bash
source "$(dirname "$0")/common.sh" || exit 1
mkdir -p build/tools
"${swift[@]}" Host/SystemMonitor.swift Tools/SamplingProbe.swift -o build/tools/sampling-probe
"${swift[@]}" Widget/WidgetSnapshotClient.swift Tools/ClientProbe.swift -o build/tools/client-probe
build/tools/sampling-probe
build/tools/client-probe
build/tools/client-probe --cache
python3 Tests/check_endpoint.py
