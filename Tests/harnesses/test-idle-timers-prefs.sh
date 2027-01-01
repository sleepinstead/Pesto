#!/bin/bash
# DarkWebsitesSetting reset deduplication.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-idle-timers-prefs.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  Tests/IdleTimersSupport/HashEngine.swift -o "$TEST_DIR/libHashEngine.dylib" \
  -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine \
  Sources/Hash/Perf/Perf.swift \
  Sources/Hash/Services/Persistence.swift \
  Sources/Hash/Services/HashLog.swift \
  Sources/Hash/Services/Scheduler.swift \
  Sources/Hash/Services/ProfileLoads.swift \
  Sources/Hash/Services/DarkWebsitesSetting.swift \
  Tests/Support/ManualScheduler.swift \
  Tests/IdleTimersPrefsTests.swift -o "$TEST_DIR/idle-timers-prefs-tests"
"$TEST_DIR/idle-timers-prefs-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/idle-timers-prefs-tests" "$HASH_TEST_KEEP/"
