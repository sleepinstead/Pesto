#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-popup-candidate.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} Sources/Hash/UI/Windows/ExtensionPopupCandidate.swift \
  Tests/ExtensionPopupCandidateTests.swift -o "$TEST_DIR/candidate-tests"
"$TEST_DIR/candidate-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/candidate-tests" "$HASH_TEST_KEEP/"
