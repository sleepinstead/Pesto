#!/bin/bash
# Arc's short-handled magnifier (ArcGlassImage): real AppKit drawing into a bitmap, without Chromium or windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-arc-glass.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/SidebarAddressField.swift Sources/Pesto/UI/Sidebar/ArcGlassImage.swift \
  Tests/ArcGlassImageTests.swift -o "$TEST_DIR/arc-glass-tests"
"$TEST_DIR/arc-glass-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/arc-glass-tests" "$PESTO_TEST_KEEP/"
