#!/bin/bash
# Runs every automated test.
set -euo pipefail
source "$(dirname "$0")/_build-path.sh"
swift test --scratch-path "$CACHE/debug" "$@"
