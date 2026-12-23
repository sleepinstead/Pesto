#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-popup-candidate.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} Sources/Pesto/UI/Windows/ExtensionPopupCandidate.swift \
  Tests/ExtensionPopupCandidateTests.swift -o "$TEST_DIR/candidate-tests"
"$TEST_DIR/candidate-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/candidate-tests" "$PESTO_TEST_KEEP/"
