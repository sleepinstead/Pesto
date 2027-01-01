#!/bin/bash
# Crash reports name the Objective-C exception that stopped Hash (crash-window-layout-exception): AppKit's
# _crashOnException: wrapped, a real view throwing in layout in a child process, no crash report left behind.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-exception-diagnostics-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun clang -c -fobjc-arc -I Sources/HashEngine/include Sources/HashEngine/ExceptionDiagnostics.m -o "$TEST_DIR/diagnostics.o"
xcrun swiftc -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} -import-objc-header Sources/HashEngine/include/HashEngine.h \
  "$TEST_DIR/diagnostics.o" Tests/ExceptionDiagnosticsTests.swift \
  -o "$TEST_DIR/exception-diagnostics-tests"
"$TEST_DIR/exception-diagnostics-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/exception-diagnostics-tests" "$HASH_TEST_KEEP/"
