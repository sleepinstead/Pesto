#!/bin/bash
# Overlay panels drawn in their browser window (InWindowPanel, bug-1927); AppKit only, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-in-window-panel-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Sources/Hash/UI/Windows/InWindowPanel.swift Tests/InWindowPanelTests.swift \
  -o "$TEST_DIR/in-window-panel-tests"
"$TEST_DIR/in-window-panel-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/in-window-panel-tests" "$HASH_TEST_KEEP/"
