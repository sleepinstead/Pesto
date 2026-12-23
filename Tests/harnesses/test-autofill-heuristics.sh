#!/bin/bash
# AppKit code suggestions and isolated form checks, off screen without Chromium or real messages.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-autofill-heuristics.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Sources/Pesto/App/AutoFillHeuristics.swift Sources/Pesto/App/VerificationField.swift Tests/AutoFillHeuristicsTests.swift \
  -o "$TEST_DIR/autofill-heuristics-tests"
"$TEST_DIR/autofill-heuristics-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/autofill-heuristics-tests" "$PESTO_TEST_KEEP/"
