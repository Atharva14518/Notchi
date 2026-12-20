#!/bin/bash
# Explicit separate publishing step; release.sh never uploads anything.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ ! -f "$ROOT/Release/local.conf" ] || source "$ROOT/Release/local.conf"
source "$ROOT/Release/release.conf"
OUT="$ROOT/dist/v$APP_VERSION-$BUILD_NUMBER"
[ "${QA_APPROVED:-}" = YES ] || { echo 'Complete MANUAL_QA.md, then set QA_APPROVED=YES.' >&2; exit 1; }
# Publish a draft first. Review its notes/assets in GitHub before marking it latest.
gh release create "v$APP_VERSION" --repo Atharva14518/Notchi --draft \
  --title "Notchi $APP_VERSION" --notes-file "$ROOT/Release/RELEASE_NOTES.md" \
  "$OUT/updates/Notchi-$APP_VERSION.dmg" "$OUT/updates/appcast.xml" "$OUT/updates/SHA256SUMS"
