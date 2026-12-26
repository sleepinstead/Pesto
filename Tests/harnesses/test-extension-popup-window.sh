#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-popup-window.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  Tests/BrowserManagerSupport/PestoEngine.swift -o "$TEST_DIR/libPestoEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine \
  -Xlinker -rpath -Xlinker @executable_path \
  Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/ExtensionPopupWindow.swift Packages/PestoCore/Sources/PestoCore/ExtensionPopupFrame.swift Packages/PestoCore/Sources/PestoCore/ExtensionPopupFocus.swift Packages/PestoCore/Sources/PestoCore/ExtensionPopover.swift Packages/PestoCore/Sources/PestoCore/ExtensionPopupCorner.swift Tests/ExtensionPopupWindowTests.swift \
  -o "$TEST_DIR/popup-window-tests"
env -u PESTO_DATA_DIR PESTO_POPUP_TEST_DATA_DIR="$TEST_DIR" "$TEST_DIR/popup-window-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/popup-window-tests" "$PESTO_TEST_KEEP/"
