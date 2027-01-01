#!/bin/bash
# The production store, AppComposition and importers on a manual clock; no Chromium or AppKit windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-store-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/Perf/Perf.swift \
  Sources/Hash/Services/Import/*.swift \
  Sources/Hash/Services/SidebarStore.swift Sources/Hash/Services/SidebarIntegrity.swift Sources/Hash/Services/Persistence.swift \
  Sources/Hash/Services/SettingsSyncService.swift Sources/Hash/Services/CloudSyncMirror.swift Sources/Hash/Services/CloudSyncTransport.swift Sources/Hash/Services/BundleDirectory.swift \
  Sources/Hash/Services/FaviconCache.swift Sources/Hash/Services/SafeStorage.swift Sources/Hash/App/EngineFramework.swift \
  Sources/Hash/Services/HashLog.swift Sources/Hash/Services/Scheduler.swift \
  Sources/Hash/App/AppComposition.swift Sources/Hash/App/FeatureFlags.swift \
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
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/store-tests" "$HASH_TEST_KEEP/"
