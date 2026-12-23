#!/bin/bash
# The production store, AppComposition and importers on a manual clock; no Chromium or AppKit windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-store-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/Services/Import/*.swift \
  Sources/Pesto/Services/SidebarStore.swift Sources/Pesto/Services/SidebarIntegrity.swift Sources/Pesto/Services/Persistence.swift \
  Sources/Pesto/Services/SettingsSyncService.swift Sources/Pesto/Services/CloudSyncMirror.swift Sources/Pesto/Services/CloudSyncTransport.swift Sources/Pesto/Services/BundleDirectory.swift \
  Tests/Support/LegacyLiveFolderResults.swift Sources/Pesto/Services/FaviconCache.swift Sources/Pesto/Services/SafeStorage.swift Sources/Pesto/App/EngineFramework.swift \
  Sources/Pesto/Services/PestoLog.swift Sources/Pesto/Services/Scheduler.swift \
  Sources/Pesto/App/AppComposition.swift Sources/Pesto/App/FeatureFlags.swift \
  Tests/Support/ManualScheduler.swift Tests/StoreTests.swift -o "$TEST_DIR/store-tests"
# The slowest tests (StoreTests.apart) run in processes of their own, at the same time as the rest, which run as
# REST processes of every REST-th test (one process took ~10 s for them, 7 Dec 2026).
REST=4
parts=()
for r in $(seq 1 $REST); do parts+=("--rest $r/$REST"); done
for p in $("$TEST_DIR/store-tests" --parts); do parts+=("--part $p"); done
pids=()
for k in "${!parts[@]}"; do
  # shellcheck disable=SC2086 # "--rest k/n" and "--part <name>" are two words each
  "$TEST_DIR/store-tests" ${parts[$k]} >"$TEST_DIR/part-$k.log" 2>&1 & pids+=($!)
done
failed=0
for k in "${!parts[@]}"; do
  wait "${pids[$k]}" || failed=1
  cat "$TEST_DIR/part-$k.log"
done
[ "$failed" = 0 ]
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/store-tests" "$PESTO_TEST_KEEP/"
