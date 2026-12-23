#!/bin/bash
# The import window's skipped list (SkippedList) off screen: a long list opens without building every row.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-skipped-list.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/ImportReport.swift Packages/PestoCore/Sources/PestoCore/ImportedAddress.swift \
  Packages/PestoCore/Sources/PestoCore/AppLinks.swift \
  Sources/Pesto/UI/Onboarding/ImportColors.swift Sources/Pesto/UI/Onboarding/SkippedList.swift \
  Tests/SkippedListTests.swift -o "$TEST_DIR/skipped-list-tests"
"$TEST_DIR/skipped-list-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/skipped-list-tests" "$PESTO_TEST_KEEP/"
