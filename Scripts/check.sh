#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build/tools
xcrun swiftc -module-cache-path "$PWD/build/ModuleCache.noindex" Shared/SystemSnapshot.swift Host/SystemMonitor.swift Tools/SamplingProbe.swift -o build/tools/sampling-probe
xcrun swiftc -module-cache-path "$PWD/build/ModuleCache.noindex" Shared/SystemSnapshot.swift Widget/WidgetSnapshotClient.swift Tools/ClientProbe.swift -o build/tools/client-probe
build/tools/sampling-probe
build/tools/client-probe
build/tools/client-probe --cache
python3 Tests/check_endpoint.py
