#!/bin/bash
# Compile production LiveCalendarClient.swift + HiddenPage against the deterministic HashEngine double.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-live-calendar-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  Tests/BrowserManagerSupport/HashEngine.swift -o "$TEST_DIR/libHashEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine \
  -Xlinker -rpath -Xlinker @executable_path \
  Packages/HashCore/Sources/HashCore/DateComparison.swift \
  Packages/HashCore/Sources/HashCore/CalendarPreview.swift \
  Packages/HashCore/Sources/HashCore/DataFolderPath.swift \
  Packages/HashCore/Sources/HashCore/Perf/*.swift \
  Sources/Hash/Perf/Perf.swift \
  Sources/Hash/Services/Persistence.swift \
  Packages/HashCore/Sources/HashCore/TabContainer.swift \
  Sources/Hash/Services/HashLog.swift \
  Sources/Hash/Services/LiveCalendarClient.swift \
  Tests/LiveCalendarLifecycleTests.swift -o "$TEST_DIR/live-calendar-tests"
HASH_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/live-calendar-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/live-calendar-tests" "$HASH_TEST_KEEP/"
