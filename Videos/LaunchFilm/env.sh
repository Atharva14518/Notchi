#!/bin/bash
# Source this file: all tools/models live in the workspace, never require sudo.
NOTCHI_FILM_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NOTCHI_WORKSPACE="$(cd "$NOTCHI_FILM_ROOT/../.." && pwd)"
export HYPERFRAMES_NO_TELEMETRY=1
export HYPERFRAMES_CACHE_DIR="$NOTCHI_WORKSPACE/build/hyperframes-cache"
export HYPERFRAMES_PYTHON="$NOTCHI_WORKSPACE/build/video-tools/bin/python"
export HYPERFRAMES_WHISPER_PATH="$NOTCHI_WORKSPACE/build/video-tools/whisper/compiled/bin/whisper-cli"
export PATH="$NOTCHI_WORKSPACE/build/video-tools/whisper/compiled/bin:$PATH"

