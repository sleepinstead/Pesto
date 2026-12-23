#!/bin/bash
# The DevTools / side panel grab strip's resize cursor goes when the strip hides (bug-994): real AppKit, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-resize-handle.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Sources/Pesto/UI/DevToolsResizeHandle.swift Tests/ResizeHandleCursorTests.swift \
  -o "$TEST_DIR/resize-handle-cursor-tests"
"$TEST_DIR/resize-handle-cursor-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/resize-handle-cursor-tests" "$PESTO_TEST_KEEP/"
