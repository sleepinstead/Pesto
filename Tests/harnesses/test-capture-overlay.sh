#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-capture-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  Tests/BrowserManagerSupport/HashEngine.swift -o "$TEST_DIR/libHashEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine \
  -Xlinker -rpath -Xlinker @executable_path \
  "${HASHCORE[@]}" Sources/Hash/Perf/Perf.swift \
  Sources/Hash/App/KeyBindings.swift Sources/Hash/Services/KeyboardLayoutCharacters.swift \
  Sources/Hash/Services/Persistence.swift Sources/Hash/Services/HashLog.swift Sources/Hash/Services/PageScript.swift \
  Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/MenuPresses.swift Sources/Hash/UI/CommandBar/FaviconMarks.swift \
  Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/BrandMark.swift \
  Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/Windows/ButtonFace.swift Sources/Hash/UI/Windows/FlatButtons.swift \
  Sources/Hash/UI/Windows/StickerArt.swift Sources/Hash/UI/Windows/CaptureStickers.swift Sources/Hash/UI/Windows/CaptureSurface.swift \
  Sources/Hash/UI/Windows/CaptureScene.swift Sources/Hash/UI/Windows/CaptureView.swift \
  Sources/Hash/UI/Windows/CaptureOverlay.swift Sources/Hash/UI/Windows/CaptureEditing.swift Sources/Hash/UI/Windows/MainWindowController+Capture.swift \
  Sources/Hash/UI/Windows/LittleWindowController+Capture.swift Sources/Hash/Services/PageCapture.swift Sources/Hash/Services/PageCaptureFreezeOverlay.swift \
  Tests/CaptureOverlaySupport/AppServices.swift Tests/CaptureOverlayTests.swift -o "$TEST_DIR/capture-tests"
HASH_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/capture-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/capture-tests" "$HASH_TEST_KEEP/"
