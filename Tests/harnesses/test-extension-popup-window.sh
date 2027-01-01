#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-popup-window.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  Tests/BrowserManagerSupport/HashEngine.swift -o "$TEST_DIR/libHashEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine \
  -Xlinker -rpath -Xlinker @executable_path \
  Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/ExtensionPopupWindow.swift Packages/HashCore/Sources/HashCore/ExtensionPopupFrame.swift Packages/HashCore/Sources/HashCore/ExtensionPopupFocus.swift Packages/HashCore/Sources/HashCore/ExtensionPopover.swift Packages/HashCore/Sources/HashCore/ExtensionPopupCorner.swift Tests/ExtensionPopupWindowTests.swift \
  -o "$TEST_DIR/popup-window-tests"
env -u HASH_DATA_DIR HASH_POPUP_TEST_DATA_DIR="$TEST_DIR" "$TEST_DIR/popup-window-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/popup-window-tests" "$HASH_TEST_KEEP/"
