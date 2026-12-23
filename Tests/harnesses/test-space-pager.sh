#!/bin/bash
# Lazy space mounting lifecycle and jump/swipe readiness rules; no Chromium or window.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-space-pager.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/SpacePagerWindow.swift Tests/SpacePagerWindowTests.swift \
  -o "$TEST_DIR/space-pager-tests"
"$TEST_DIR/space-pager-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/space-pager-tests" "$PESTO_TEST_KEEP/"
