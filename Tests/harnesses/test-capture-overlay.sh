#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-capture-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  Tests/BrowserManagerSupport/PestoEngine.swift -o "$TEST_DIR/libPestoEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine \
  -Xlinker -rpath -Xlinker @executable_path \
  "${PESTOCORE[@]}" Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/App/KeyBindings.swift Sources/Pesto/Services/KeyboardLayoutCharacters.swift \
  Sources/Pesto/Services/Persistence.swift Sources/Pesto/Services/PestoLog.swift Sources/Pesto/Services/PageScript.swift \
  Sources/Pesto/UI/Windows/CaptureOverlay.swift Sources/Pesto/UI/Windows/CaptureEditing.swift Sources/Pesto/UI/Windows/MainWindowController+Capture.swift \
  Sources/Pesto/UI/Windows/LittleWindowController+Capture.swift Sources/Pesto/Services/PageCapture.swift Sources/Pesto/Services/PageCaptureFreezeOverlay.swift \
  Tests/CaptureOverlaySupport/AppServices.swift Tests/CaptureOverlayTests.swift -o "$TEST_DIR/capture-tests"
PESTO_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/capture-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/capture-tests" "$PESTO_TEST_KEEP/"
