#!/bin/bash
# Production sidebar lifecycle and shared hit geometry; no Chromium/profile/input events.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-sidebar-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" \
  Sources/Pesto/UI/Windows/FloatingSidebar.swift Sources/Pesto/UI/Windows/InWindowPanel.swift Sources/Pesto/App/FeatureFlags.swift Sources/Pesto/UI/Windows/FloatingSidebarGround.swift Sources/Pesto/UI/WindowColourProbe.swift Sources/Pesto/UI/Windows/FullScreenTitleBarBacking.swift Sources/Pesto/UI/Windows/WindowLights.swift Sources/Pesto/UI/Windows/ChromiumWindowCorners.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/PointerHover.swift Sources/Pesto/UI/ResizeHandleView.swift \
  Tests/FloatingSidebarTests.swift \
  -o "$TEST_DIR/sidebar-tests"
"$TEST_DIR/sidebar-tests"
# Again with the sidebar drawn in the browser window instead of its panels (bug-1927).
PESTO_FLAGS=sidebar=window "$TEST_DIR/sidebar-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-tests" "$PESTO_TEST_KEEP/"
