#!/bin/bash
# Picture in Picture overlay under trackpad events: the real overlay window and view over a stand-in for Chromium's window (transparent, click-through), events routed by AppKit, no Chromium (bug-534, bug-573).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-pip-overlay.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  Tests/PictureInPictureSupport/HashEngine.swift -o "$TEST_DIR/libHashEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library -D HASH_PIP_OVERLAY_HARNESS ${HASH_TEST_SWIFTC_FLAGS:-} "${HASHCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine \
  Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/PictureInPicture/PictureInPictureChrome.swift Sources/Hash/UI/PictureInPicture/PictureInPictureControls.swift \
  Sources/Hash/UI/PictureInPicture/ChromiumPictureInPictureSeal.swift Tests/Support/TestGesture.swift Sources/Hash/UI/Windows/InWindowPanel.swift \
  Tests/PictureInPictureSupport/AppServices.swift Tests/PictureInPictureOverlayTests.swift \
  -o "$TEST_DIR/pip-overlay-tests"
HASH_DATA_DIR="$TEST_DIR" "$TEST_DIR/pip-overlay-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/pip-overlay-tests" "$HASH_TEST_KEEP/"
