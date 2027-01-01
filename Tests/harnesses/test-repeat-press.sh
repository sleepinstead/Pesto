#!/bin/bash
# A sidebar button's repeated presses go on to the view under the pointer (bug-1347), and one that view hands back stops
# at the button (crash-sidebar-button-press-loop). Real AppKit views in an offscreen window; no Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-repeat-press.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Sources/Hash/UI/Sidebar/List/RepeatPress.swift Tests/RepeatPressTests.swift \
  -o "$TEST_DIR/repeat-press-tests"
"$TEST_DIR/repeat-press-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/repeat-press-tests" "$HASH_TEST_KEEP/"
