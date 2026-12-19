#!/bin/bash
# Render the production views with deterministic fixtures in both supported languages.
source "$(dirname "$0")/common.sh" || exit 1
export TZ=UTC
bundle=build/preview/Render.app/Contents
binary="$bundle/MacOS/Render"
mkdir -p "$bundle/MacOS" "$bundle/Resources" build/preview/cache docs/images
cp -R Shared/*.lproj "$bundle/Resources/"
xcrun swiftc -module-cache-path build/preview/cache \
    Shared/SystemSnapshot.swift Shared/SnapshotView.swift Tools/RenderPreview.swift -o "$binary"
if (( $# > 0 )); then
    [[ $# -le 2 && "$1" != -* ]] || fail "Usage: $0 [snapshot.json [suffix]]" 2
    exec "$binary" "$@"
fi

# Isolate the Chinese render so only its composite image reaches docs/images.
(
    cd build/preview
    mkdir -p docs/images build
    Render.app/Contents/MacOS/Render -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
    cp docs/images/preview.png ../../docs/images/preview.zh-CN.png
)
"$binary" -AppleLanguages '(en)' -AppleLocale en_GB
