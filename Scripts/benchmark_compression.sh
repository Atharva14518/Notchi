#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p build Tests/Fixtures
if [ "${REGENERATE_FIXTURES:-0}" = 1 ] || [ ! -f Tests/Fixtures/text-heavy.pdf ]; then
  xcrun swiftc -target "$(uname -m)-apple-macos14.0" -module-cache-path build/ModuleCache Scripts/make_compression_fixtures.swift -o build/make-compression-fixtures
  build/make-compression-fixtures Tests/Fixtures
  python3 Scripts/make_compression_packages.py
fi
if [ ! -s Tests/Fixtures/video.mp4 ]; then
  Resources/ffmpeg -hide_banner -loglevel error -loop 1 -i Tests/Fixtures/large.jpg -t 3 \
    -vf scale=1280:960 -c:v h264_videotoolbox -allow_sw 1 -b:v 1500k -pix_fmt yuv420p -y Tests/Fixtures/video.mp4
fi
python3 Scripts/generate_project.py
xcodebuild -project Notchi.xcodeproj -scheme Notchi -configuration Debug -derivedDataPath build \
  -destination 'platform=macOS' -only-testing:NotchiTests/CompressionEngineTests test CODE_SIGNING_ALLOWED=NO > build/compression-tests.log 2>&1
python3 - <<'PY'
import csv
from pathlib import Path
rows = list(csv.DictReader(Path('build/compression-benchmark.csv').open()))
print('| File | Preset | Before (bytes) | After (bytes) | Saved | State |')
print('|---|---|---:|---:|---:|---|')
for r in rows:
    print(f'| {r["file"]} | {r["preset"]} | {int(r["before"]):,} | {int(r["after"]):,} | {r["saved_percent"]}% | {r["state"]} |')
PY
