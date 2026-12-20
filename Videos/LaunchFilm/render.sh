#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ./env.sh
NOTCHI_FILM_FORMAT="${1:-16x9}"
case "$NOTCHI_FILM_FORMAT" in 16x9|9x16) ;; *) echo 'Use 16x9 or 9x16' >&2; exit 2;; esac
python3 build.py --format "$NOTCHI_FILM_FORMAT"
node_modules/.bin/hyperframes render --output "renders/notchi-$NOTCHI_FILM_FORMAT.mp4" \
  --fps 60 --quality standard --crf 23 --workers 1 --low-memory-mode \
  --video-frame-format png --frames-cache-dir "$NOTCHI_WORKSPACE/build/hyperframes-cache/frames"
# Final AAC loudness pass; keep the already-rendered CRF-23 video stream intact.
python3 finish_audio.py "renders/notchi-$NOTCHI_FILM_FORMAT.mp4"
python3 verify_delivery.py --format "$NOTCHI_FILM_FORMAT"

