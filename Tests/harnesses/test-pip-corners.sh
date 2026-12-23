#!/bin/bash
# Picture in Picture hover controls stay inside the window's rounded corners: the real controls in an off-screen window, no Chromium (bug-463).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-pip-corners.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Sources/Pesto/UI/PictureInPicture/PictureInPictureControls.swift \
  Packages/PestoCore/Sources/PestoCore/PictureInPictureLayout.swift Packages/PestoCore/Sources/PestoCore/PictureInPictureScrubber.swift Packages/PestoCore/Sources/PestoCore/PictureInPictureThrow.swift \
  Packages/PestoCore/Sources/PestoCore/PictureInPictureGesture.swift \
  Tests/PictureInPictureCornersTests.swift \
  -o "$TEST_DIR/pip-corners-tests"
"$TEST_DIR/pip-corners-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/pip-corners-tests" "$PESTO_TEST_KEEP/"
