#!/bin/bash
# Optional local benchmark. Only stop the child launched by this script.
source "$(dirname "$0")/../Scripts/common.sh" || exit 1
binary="$app/Contents/MacOS/$name"
if pgrep -x "$name" >/dev/null; then fail "Please quit MyStats before running the comparison."; fi
[[ -x "$binary" ]] || fail "Build MyStats with ./Scripts/build.sh first."
mkdir -p build/diagnostics
report=$(mktemp -d "$PWD/build/diagnostics/sensors.XXXXXXXX")
pid=''
stop_child() {
    if [[ -n "$pid" ]]; then
        kill -TERM "$pid" 2>/dev/null || true
        wait "$pid" || true
        pid=''
    fi
}
trap stop_child EXIT
trap 'exit 1' INT TERM
for mode in off on; do
    if [[ "$mode" == off ]]; then flag=NO; else flag=YES; fi
    "$binary" -temperatureEnabled "$flag" &
    pid=$!
    sleep 12
    kill -0 "$pid"
    curl --noproxy '*' --fail --max-time 3 --silent --show-error \
        http://127.0.0.1:49761/snapshot > "$report/$mode-snapshot.json"
    python3 Tools/measure_host.py "$pid" 120 > "$report/$mode-performance.json"
    stop_child
done
echo "Local measurements saved in $report"
