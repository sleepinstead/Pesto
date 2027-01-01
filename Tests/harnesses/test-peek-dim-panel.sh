#!/bin/bash
# The click catcher behind a Peek (PeekDimPanel) and the focus rule for page windows hung on Hash windows (ChromiumChildFocus).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-peek-panel.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Packages/HashCore/Sources/HashCore/PeekLayout.swift Packages/HashCore/Sources/HashCore/PeekControlLook.swift \
  Sources/Hash/UI/Windows/PeekDimPanel.swift \
  Sources/Hash/UI/Windows/ChromiumChildFocus.swift Tests/PeekDimPanelTests.swift \
  -o "$TEST_DIR/peek-panel-tests"
"$TEST_DIR/peek-panel-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/peek-panel-tests" "$HASH_TEST_KEEP/"
