#!/bin/bash
# Page-top window dragging: cursor priority, event delivery, resize edges and child-window coordinates.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-window-grabber-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path "$TEST_DIR/cache" ${HASH_TEST_SWIFTC_FLAGS:-} \
  Packages/HashCore/Sources/HashCore/PageTopDrag.swift \
  Sources/Hash/UI/Windows/WindowContentGrabber.swift Tests/WindowContentGrabberTests.swift \
  -o "$TEST_DIR/window-grabber-tests"
"$TEST_DIR/window-grabber-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/window-grabber-tests" "$HASH_TEST_KEEP/"
