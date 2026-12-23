#!/bin/bash
# The toast's own layers (ShinyToast) in a window that is never ordered in: cut by a narrow window, its text ends in "…"
# before its buttons; whole again in a wide one, its text drawn as before. No Chromium or visible window.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-shiny-toast.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/UI/Windows/ShinyToast.swift Tests/Support/TestGesture.swift Sources/Pesto/UI/Windows/InWindowPanel.swift \
  Tests/ShinyToastTests.swift -o "$TEST_DIR/shiny-toast-tests"
"$TEST_DIR/shiny-toast-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/shiny-toast-tests" "$PESTO_TEST_KEEP/"
