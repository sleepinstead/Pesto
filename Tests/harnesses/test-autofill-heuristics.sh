#!/bin/bash
# AppKit code suggestions and isolated form checks, off screen without Chromium or real messages.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-autofill-heuristics.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Sources/Hash/App/AutoFillHeuristics.swift Sources/Hash/App/VerificationField.swift Tests/AutoFillHeuristicsTests.swift \
  -o "$TEST_DIR/autofill-heuristics-tests"
"$TEST_DIR/autofill-heuristics-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/autofill-heuristics-tests" "$HASH_TEST_KEEP/"
