#!/bin/bash
# Compile production LiveCalendarClient.swift + HiddenPage against the deterministic PestoEngine double.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-live-calendar-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  Tests/BrowserManagerSupport/PestoEngine.swift -o "$TEST_DIR/libPestoEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine \
  -Xlinker -rpath -Xlinker @executable_path \
  Packages/PestoCore/Sources/PestoCore/DateComparison.swift \
  Packages/PestoCore/Sources/PestoCore/CalendarPreview.swift \
  Packages/PestoCore/Sources/PestoCore/DataFolderPath.swift \
  Packages/PestoCore/Sources/PestoCore/Perf/*.swift \
  Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/Services/Persistence.swift \
  Packages/PestoCore/Sources/PestoCore/TabContainer.swift \
  Sources/Pesto/Services/PestoLog.swift \
  Sources/Pesto/Services/LiveCalendarClient.swift \
  Tests/LiveCalendarLifecycleTests.swift -o "$TEST_DIR/live-calendar-tests"
PESTO_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/live-calendar-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/live-calendar-tests" "$PESTO_TEST_KEEP/"
