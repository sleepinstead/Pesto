#!/bin/bash
# The theme's grain over the main window: tiled by Core Animation, no window-sized backing store, same pixels.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-theme-noise.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Sources/Pesto/UI/ThemeNoise.swift Packages/PestoCore/Sources/PestoCore/ThemeOverlay.swift Tests/ThemeNoiseTests.swift \
  -o "$TEST_DIR/theme-noise-tests"
"$TEST_DIR/theme-noise-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/theme-noise-tests" "$PESTO_TEST_KEEP/"
