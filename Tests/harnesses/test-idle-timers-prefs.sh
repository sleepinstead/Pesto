#!/bin/bash
# DarkWebsitesSetting reset deduplication and idle timer lifecycle for LiveFolderManager.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-idle-timers-prefs.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  Tests/IdleTimersSupport/PestoEngine.swift -o "$TEST_DIR/libPestoEngine.dylib" \
  -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine \
  Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/Services/Persistence.swift \
  Sources/Pesto/Services/PestoLog.swift \
  Sources/Pesto/Services/Scheduler.swift \
  Sources/Pesto/Services/ProfileLoads.swift \
  Sources/Pesto/Services/DarkWebsitesSetting.swift \
  Sources/Pesto/Services/LiveFolderManager.swift \
  Tests/Support/ManualScheduler.swift \
  Tests/IdleTimersPrefsTests.swift -o "$TEST_DIR/idle-timers-prefs-tests"
"$TEST_DIR/idle-timers-prefs-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/idle-timers-prefs-tests" "$PESTO_TEST_KEEP/"
