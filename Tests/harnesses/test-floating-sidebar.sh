#!/bin/bash
# Production sidebar lifecycle and shared hit geometry; no Chromium/profile/input events.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-sidebar-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" \
  Sources/Hash/UI/Windows/FloatingSidebar.swift Sources/Hash/UI/Windows/InWindowPanel.swift Sources/Hash/App/FeatureFlags.swift Sources/Hash/UI/Windows/FloatingSidebarGround.swift Sources/Hash/UI/WindowColourProbe.swift Sources/Hash/UI/Windows/FullScreenTitleBarBacking.swift Sources/Hash/UI/Windows/WindowLights.swift Sources/Hash/UI/Windows/ChromiumWindowCorners.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/PointerHover.swift Sources/Hash/UI/ResizeHandleView.swift \
  Tests/FloatingSidebarTests.swift \
  -o "$TEST_DIR/sidebar-tests"
"$TEST_DIR/sidebar-tests"
# Again with the sidebar drawn in the browser window instead of its panels (bug-1927).
HASH_FLAGS=sidebar=window "$TEST_DIR/sidebar-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-tests" "$HASH_TEST_KEEP/"
