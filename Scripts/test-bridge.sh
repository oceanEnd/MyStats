#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -ne 0 ]]; then
    echo "Usage: $0" >&2
    exit 2
fi
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build/tests
xcrun swiftc -parse-as-library -module-cache-path "$PWD/build/tests/cache" \
    Shared/SystemSnapshot.swift Host/LocalSnapshotServer.swift Widget/WidgetSnapshotClient.swift \
    Tests/Bridge/main.swift -o build/tests/BridgeTests
exec build/tests/BridgeTests
