#!/bin/bash
# Reads a diagnostic file made by the app:  scripts/diagnose.sh "path/to/Session 2026-12-30 14-05-32.maestra.json"
set -euo pipefail
START="$PWD"
source "$(dirname "$0")/_build-path.sh"
swift build -c release --scratch-path "$CACHE/release" --product maestra-diagnose
BIN="$(swift build -c release --scratch-path "$CACHE/release" --show-bin-path)/maestra-diagnose"
cd "$START"
"$BIN" "$@"
