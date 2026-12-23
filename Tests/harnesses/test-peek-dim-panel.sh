#!/bin/bash
# The click catcher behind a Peek (PeekDimPanel) and the focus rule for page windows hung on Pesto windows (ChromiumChildFocus).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-peek-panel.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/PeekLayout.swift Packages/PestoCore/Sources/PestoCore/PeekControlLook.swift \
  Sources/Pesto/UI/Windows/PeekDimPanel.swift \
  Sources/Pesto/UI/Windows/ChromiumChildFocus.swift Tests/PeekDimPanelTests.swift \
  -o "$TEST_DIR/peek-panel-tests"
"$TEST_DIR/peek-panel-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/peek-panel-tests" "$PESTO_TEST_KEEP/"
