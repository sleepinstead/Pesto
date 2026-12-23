#!/bin/bash
# The production page manager against a stand-in for the engine; no Chromium or profile I/O.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-lifecycle-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  Tests/BrowserManagerSupport/PestoEngine.swift -o "$TEST_DIR/libPestoEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
S=Sources/Pesto/Services
# LinkTabPlacement+Popups.swift again, on the stand-in LinkTabPlacement.
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine Sources/Pesto/Perf/Perf.swift \
  $S/BrowserManager.swift $S/BrowserManager+BlockedPopups.swift $S/BrowserManager+Find.swift $S/BrowserManager+Reader.swift \
  $S/{PageLoading,FaviconCache,PageStyle,PageCloseAsk,NowPlaying,NowPlayingArtwork,PageScript,Scheduler,DevToolsToggle}.swift \
  $S/{PestoLog,PageProbe,Persistence,CaptureAccess,SparePages,PageHistoryStore,ToolbarSampler,PageCapture,PageCaptureFreezeOverlay,PageEngines}.swift \
  Packages/PestoCore/Sources/PestoCore/LinkTabPlacement+Popups.swift \
  Tests/Support/ManualScheduler.swift Tests/BrowserManagerSupport/AppServices.swift \
  Tests/BrowserManagerLifecycleTests.swift -o "$TEST_DIR/lifecycle-tests"
PESTO_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/lifecycle-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/lifecycle-tests" "$TEST_DIR/libPestoEngine.dylib" "$PESTO_TEST_KEEP/"
