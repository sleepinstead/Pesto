#!/bin/bash
# Arc's short-handled magnifier (ArcGlassImage): real AppKit drawing into a bitmap, without Chromium or windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-arc-glass.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Packages/HashCore/Sources/HashCore/SidebarAddressField.swift Sources/Hash/UI/Sidebar/ArcGlassImage.swift \
  Tests/ArcGlassImageTests.swift -o "$TEST_DIR/arc-glass-tests"
"$TEST_DIR/arc-glass-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/arc-glass-tests" "$HASH_TEST_KEEP/"
