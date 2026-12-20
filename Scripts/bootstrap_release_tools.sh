#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="$ROOT/.release-tools"
mkdir -p "$TOOLS"
fetch() {
  local url="$1" output="$2" hash="$3"
  if [ -f "$output" ] && echo "$hash  $output" | shasum -a 256 --check --status; then return; fi
  curl --fail --location --silent --show-error --proto '=https' --retry 2 --connect-timeout 20 --max-time 1800 "$url" -o "$output"
  echo "$hash  $output" | shasum -a 256 --check --status || { rm -f "$output"; echo 'Tool checksum mismatch' >&2; exit 1; }
}
if [ ! -x "$TOOLS/Sparkle/bin/generate_appcast" ]; then
  fetch 'https://github.com/sparkle-project/Sparkle/releases/download/2.10.0/Sparkle-2.10.0.tar.xz' "$TOOLS/sparkle.tar.xz" c2bf58aa8387266ac179357b1415d6f2635f044da8be41042af32425dae6da0c
  mkdir -p "$TOOLS/Sparkle"
  tar -xf "$TOOLS/sparkle.tar.xz" -C "$TOOLS/Sparkle"
fi
if [ ! -x "$TOOLS/create-dmg/create-dmg" ]; then
  # Pinned source archive and digest; contains required support/template files.
  fetch 'https://codeload.github.com/create-dmg/create-dmg/tar.gz/refs/tags/v1.3.0' "$TOOLS/create-dmg.tar.gz" c50d2bc97c3d6292642bac55f530d247eaf4bf65ee605f26b4caf339383e381c
  tar -xf "$TOOLS/create-dmg.tar.gz" -C "$TOOLS"
  mv "$TOOLS/create-dmg-1.3.0" "$TOOLS/create-dmg"
fi
if [ "${NOTCHI_TOOLS_ONLY:-NO}" != YES ]; then
if [ ! -d "$ROOT/Packages/Sparkle/Sparkle.xcframework" ]; then
  xcodebuild -create-xcframework -framework "$TOOLS/Sparkle/Sparkle.framework" -output "$ROOT/Packages/Sparkle/Sparkle.xcframework" >/dev/null
fi
if [ ! -d "$ROOT/Packages/Sentry/Sentry.xcframework" ]; then
  python3 "$ROOT/Scripts/fetch_release_asset.py" \
    'https://github.com/getsentry/sentry-cocoa/releases/download/9.30.2/Sentry.xcframework.zip' \
    "$TOOLS/Sentry-9.30.2.zip" 79124560 593897dbdee24febeef45208b13960a4b389c5dbd25f64b1b3cb94c30291ed55
  ditto -x -k "$TOOLS/Sentry-9.30.2.zip" "$ROOT/Packages/Sentry"
fi
fi
printf 'Pinned release tools prepared.\n'
