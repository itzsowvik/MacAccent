#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN_DIR="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"

EXTRA_FLAGS=()
if [[ -d "$PLUGIN_DIR" ]]; then
    EXTRA_FLAGS+=(-Xswiftc -plugin-path -Xswiftc "$PLUGIN_DIR")
fi

# shellcheck disable=SC2086
swift test --package-path "$ROOT_DIR" ${SWIFT_TEST_FLAGS:-} "${EXTRA_FLAGS[@]}" "$@"
