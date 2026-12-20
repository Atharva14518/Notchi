#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p build
touch build/run-large-file-benchmarks
trap 'rm -f build/run-large-file-benchmarks' EXIT
python3 Scripts/generate_project.py
NOTCHI_LARGE_BENCHMARKS=1 xcodebuild -project Notchi.xcodeproj -scheme Notchi -configuration Debug \
  -derivedDataPath build -destination 'platform=macOS' -parallel-testing-enabled NO \
  -only-testing:NotchiTests/LargeFileBenchmarks test CODE_SIGNING_ALLOWED=NO > build/large-file-tests.log 2>&1
python3 - <<'PY'
import csv
from pathlib import Path
print('| Type | Input MB | Time s | Peak MiB | Main gap ms | State |')
print('|---|---:|---:|---:|---:|---|')
for r in csv.DictReader(Path('build/large-file-benchmark.csv').open()):
    print(f'| {r["type"]} | {int(r["input_bytes"])/1e6:.1f} | {r["seconds"]} | {int(r["peak_physical_bytes"])/1048576:.1f} | {r["max_main_gap_ms"]} | {r["state"]} |')
PY
