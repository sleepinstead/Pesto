#!/bin/bash
# Pesto's toast on a window that is never ordered in: its card, buttons, key and place, how it leaves, and its cut text.
# No Chromium or visible window. PESTO_TOAST_SNAPSHOTS=<dir> writes a picture of each kind, dark and light.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-toast.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/UI/Colors.swift Sources/Pesto/UI/RoundedMask.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/GlassGround.swift Sources/Pesto/UI/BrandMark.swift Sources/Pesto/UI/Windows/ButtonFace.swift Sources/Pesto/UI/Windows/PestoToast.swift \
  Tests/Support/TestGesture.swift Sources/Pesto/UI/Windows/InWindowPanel.swift Tests/PestoToastTests.swift -o "$TEST_DIR/toast-tests"
"$TEST_DIR/toast-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/toast-tests" "$PESTO_TEST_KEEP/"
