#!/bin/bash
# The production page manager against a stand-in for the engine; no Chromium or profile I/O.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-lifecycle-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  Tests/BrowserManagerSupport/HashEngine.swift -o "$TEST_DIR/libHashEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
S=Sources/Hash/Services
# LinkTabPlacement+Popups.swift again, on the stand-in LinkTabPlacement.
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine Sources/Hash/Perf/Perf.swift \
  $S/BrowserManager.swift $S/BrowserManager+BlockedPopups.swift $S/BrowserManager+Find.swift $S/BrowserManager+Reader.swift \
  $S/{PageLoading,FaviconCache,PageStyle,PageCloseAsk,NowPlaying,NowPlayingArtwork,PageScript,Scheduler,DevToolsToggle}.swift \
  $S/{HashLog,PageProbe,Persistence,CaptureAccess,SparePages,PageHistoryStore,ToolbarSampler,PageCapture,PageCaptureFreezeOverlay,PageEngines}.swift \
  Packages/HashCore/Sources/HashCore/LinkTabPlacement+Popups.swift \
  Tests/Support/ManualScheduler.swift Tests/BrowserManagerSupport/AppServices.swift \
  Tests/BrowserManagerLifecycleTests.swift -o "$TEST_DIR/lifecycle-tests"
HASH_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/lifecycle-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/lifecycle-tests" "$TEST_DIR/libHashEngine.dylib" "$HASH_TEST_KEEP/"
