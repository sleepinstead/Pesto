#!/bin/bash
# Picture in Picture overlay under trackpad events: the real overlay window and view over a stand-in for Chromium's window (transparent, click-through), events routed by AppKit, no Chromium (bug-534, bug-573).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-pip-overlay.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  Tests/PictureInPictureSupport/PestoEngine.swift -o "$TEST_DIR/libPestoEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library -D PESTO_PIP_OVERLAY_HARNESS ${PESTO_TEST_SWIFTC_FLAGS:-} "${PESTOCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine \
  Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/PictureInPicture/PictureInPictureChrome.swift Sources/Pesto/UI/PictureInPicture/PictureInPictureControls.swift \
  Sources/Pesto/UI/PictureInPicture/ChromiumPictureInPictureSeal.swift Tests/Support/TestGesture.swift Sources/Pesto/UI/Windows/InWindowPanel.swift \
  Tests/PictureInPictureSupport/AppServices.swift Tests/PictureInPictureOverlayTests.swift \
  -o "$TEST_DIR/pip-overlay-tests"
PESTO_DATA_DIR="$TEST_DIR" "$TEST_DIR/pip-overlay-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/pip-overlay-tests" "$PESTO_TEST_KEEP/"
