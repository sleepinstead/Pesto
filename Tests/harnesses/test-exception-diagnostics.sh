#!/bin/bash
# Crash reports name the Objective-C exception that stopped Pesto (crash-window-layout-exception): AppKit's
# _crashOnException: wrapped, a real view throwing in layout in a child process, no crash report left behind.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-exception-diagnostics-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun clang -c -fobjc-arc -I Sources/PestoEngine/include Sources/PestoEngine/ExceptionDiagnostics.m -o "$TEST_DIR/diagnostics.o"
xcrun swiftc -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} -import-objc-header Sources/PestoEngine/include/PestoEngine.h \
  "$TEST_DIR/diagnostics.o" Tests/ExceptionDiagnosticsTests.swift \
  -o "$TEST_DIR/exception-diagnostics-tests"
"$TEST_DIR/exception-diagnostics-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/exception-diagnostics-tests" "$PESTO_TEST_KEEP/"
