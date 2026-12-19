set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
name=MyStats
app="$PWD/build/Build/Products/Release/$name.app"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

fail() {
    echo "$1" >&2
    exit "${2:-1}"
}

swift=(xcrun swiftc -module-cache-path "$PWD/build/ModuleCache.noindex" Shared/SystemSnapshot.swift)
sensors=(-import-objc-header Host/SensorBridge.h Host/SystemMonitor.swift
         Host/GPUMonitor.swift Host/TemperatureMonitor.swift)
