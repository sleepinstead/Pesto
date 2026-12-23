#!/bin/bash
# The clip over the sidebar's space pages, on a real view: its size follows the column at once (bug-679) and the next space
# never shows over the page. No Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-pager-mask.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Sources/Pesto/UI/Sidebar/List/PagerMask.swift Tests/PagerMaskTests.swift \
  -o "$TEST_DIR/pager-mask-tests"
"$TEST_DIR/pager-mask-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/pager-mask-tests" "$PESTO_TEST_KEEP/"
