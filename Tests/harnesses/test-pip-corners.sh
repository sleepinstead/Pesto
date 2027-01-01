#!/bin/bash
# Picture in Picture hover controls stay inside the window's rounded corners: the real controls in an off-screen window, no Chromium (bug-463).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-pip-corners.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Sources/Hash/UI/PictureInPicture/PictureInPictureControls.swift \
  Packages/HashCore/Sources/HashCore/PictureInPictureLayout.swift Packages/HashCore/Sources/HashCore/PictureInPictureScrubber.swift Packages/HashCore/Sources/HashCore/PictureInPictureThrow.swift \
  Packages/HashCore/Sources/HashCore/PictureInPictureGesture.swift \
  Tests/PictureInPictureCornersTests.swift \
  -o "$TEST_DIR/pip-corners-tests"
"$TEST_DIR/pip-corners-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/pip-corners-tests" "$HASH_TEST_KEEP/"
