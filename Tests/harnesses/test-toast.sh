#!/bin/bash
# Hash's toast on a window that is never ordered in: its card, buttons, key and place, how it leaves, and its cut text.
# No Chromium or visible window. HASH_TOAST_SNAPSHOTS=<dir> writes a picture of each kind, dark and light.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-toast.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/BrandMark.swift Sources/Hash/UI/Windows/ButtonFace.swift Sources/Hash/UI/Windows/HashToast.swift \
  Tests/Support/TestGesture.swift Sources/Hash/UI/Windows/InWindowPanel.swift Tests/HashToastTests.swift -o "$TEST_DIR/toast-tests"
"$TEST_DIR/toast-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/toast-tests" "$HASH_TEST_KEEP/"
