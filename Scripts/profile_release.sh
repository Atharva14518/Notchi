#!/bin/bash
# Attach only. This script never changes settings, opens files or quits the app.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:?Usage: Scripts/profile_release.sh /Applications/Notchi.app [pid]}"
PID="${2:-$(pgrep -x Notchi || true)}"
[[ "$PID" =~ ^[0-9]+$ ]] || { echo 'Run one Notchi instance, or supply its PID.' >&2; exit 1; }
EXECUTABLE="$APP/Contents/MacOS/Notchi"
ACTUAL="$(ps -p "$PID" -o comm= | sed 's/^ *//')"
[ "$ACTUAL" = "$EXECUTABLE" ] || { echo 'PID is not the supplied app.' >&2; exit 1; }
OUT="$ROOT/build/profiles/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
echo 'Keep the panel collapsed with no actions or pointer movement. Settle for 60s before running.'
python3 "$ROOT/Scripts/measure_idle.py" "$PID" "$OUT/idle.json"
xcrun xctrace record --template 'Time Profiler' --attach "$PID" --time-limit 30s --output "$OUT/TimeProfiler.trace" > "$OUT/time-profiler.log" 2>&1
if ! xcrun xctrace record --template 'Leaks' --attach "$PID" --time-limit 30s --output "$OUT/Leaks.trace" > "$OUT/leaks.log" 2>&1; then
  echo 'Leaks attach unavailable on this hardened build. Use a local profiling copy; see HOW_TO_SHIP.md.'
fi
xcrun clang "$ROOT/Scripts/physical_footprint.c" -o "$ROOT/build/notchi-footprint"
"$ROOT/build/notchi-footprint" "$PID" > "$OUT/footprint.json" || true
vmmap -summary "$PID" > "$OUT/vmmap.txt" 2>&1 || true
# RSS and footprint differ; do not replace one metric with the other.
echo "Private profiling results: $OUT"
cat "$OUT/idle.json"
echo 'Review footprint and leaks in Instruments. Do not publish raw traces.'
