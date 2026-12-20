#!/bin/bash
# Never packages or publishes this debuggable copy; verify_release rejects it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="${1:?Pass the signed Release .app}"
OUT="$ROOT/build/profiling/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
ditto "$SOURCE" "$OUT/Notchi.app"
/usr/libexec/PlistBuddy -c 'Add :NotchiProfilingBuild bool true' "$OUT/Notchi.app/Contents/Info.plist"
IDENTITY="$(tr -d '\n' < "$ROOT/Release/SelfSignedFingerprint.txt")"
python3 "$ROOT/Scripts/sign_release.py" "$OUT/Notchi.app" --identity "$IDENTITY" \
  --mode selfsigned --fingerprint "$IDENTITY" --profiling-copy > "$OUT/signing.log" 2>&1
printf '%s\n' "$OUT/Notchi.app"
