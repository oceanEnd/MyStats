#!/bin/bash
# Render the production views with deterministic fixtures in both supported languages.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export TZ=UTC
bundle=build/preview/Render.app/Contents
binary="$bundle/MacOS/Render"
mkdir -p "$bundle/MacOS" "$bundle/Resources" build/preview/cache docs/images
cp -R Shared/*.lproj "$bundle/Resources/"
xcrun swiftc -module-cache-path build/preview/cache \
    Shared/SystemSnapshot.swift Shared/SnapshotView.swift Tools/RenderPreview.swift -o "$binary"
if (( $# > 0 )); then
    if (( $# > 2 )) || [[ "$1" == -* ]]; then
        echo "Usage: $0 [snapshot.json [suffix]]" >&2
        exit 2
    fi
    exec "$binary" "$@"
fi

# Render the Chinese edition under build/ so neither the English README nor
# the individual English previews are overwritten during a language change.
(
    cd build/preview
    mkdir -p docs/images build
    Render.app/Contents/MacOS/Render -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
    cp docs/images/preview.png ../../docs/images/preview.zh-CN.png
)
"$binary" -AppleLanguages '(en)' -AppleLocale en_GB
