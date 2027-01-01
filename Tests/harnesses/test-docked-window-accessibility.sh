#!/bin/bash
# Docked child windows answer accessibility as parts of their parent window (bug-391); real
# offscreen windows, no Chromium, no accessibility permission, no input events.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-docked-ax-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
# The attach with AppKit's exceptions caught (crash-child-window-attach-exception) is Objective-C: Swift can't catch.
xcrun clang -c -fobjc-arc -I Sources/HashEngine/include Sources/HashEngine/ChildWindowAttach.m -o "$TEST_DIR/attach.o"
xcrun swiftc -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} -import-objc-header Sources/HashEngine/include/HashEngine.h \
  "$TEST_DIR/attach.o" Sources/Hash/UI/Windows/DockedWindowAccessibility.swift \
  Packages/HashCore/Sources/HashCore/WindowManagers.swift \
  Tests/DockedWindowAccessibilityTests.swift \
  -o "$TEST_DIR/docked-ax-tests"
"$TEST_DIR/docked-ax-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/docked-ax-tests" "$HASH_TEST_KEEP/"
