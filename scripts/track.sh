#!/bin/bash
# Traces both hands in a video:  scripts/track.sh path/to/video.mov [--dominant left]
set -euo pipefail
START="$PWD"
source "$(dirname "$0")/_build-path.sh"
swift build -c release --scratch-path "$CACHE/release" --product maestra-track
BIN="$(swift build -c release --scratch-path "$CACHE/release" --show-bin-path)/maestra-track"
OUT="$PWD/Output"
cd "$START"
"$BIN" --out "$OUT" "$@"
