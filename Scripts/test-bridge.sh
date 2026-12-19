#!/bin/bash
source "$(dirname "$0")/common.sh" || exit 1
[[ $# == 0 ]] || fail "Usage: $0" 2
mkdir -p build/tests
xcrun swiftc -parse-as-library -module-cache-path "$PWD/build/tests/cache" \
    Shared/SystemSnapshot.swift Host/LocalSnapshotServer.swift Widget/WidgetSnapshotClient.swift \
    Tests/Bridge/main.swift -o build/tests/BridgeTests
exec build/tests/BridgeTests
