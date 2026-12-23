#!/bin/bash
# Right-click or hold Back or Forward (bug-416): the history menu's view and window off screen, and
# the button's hold. PESTO_BACK_FORWARD_MENU_SNAPSHOT=<png> also draws the menu there.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-back-forward-menu-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/BackForwardMenu.swift \
  Sources/Pesto/UI/Sidebar/SidebarCreationMenu.swift \
  Sources/Pesto/UI/BackForwardMenuView.swift \
  Sources/Pesto/UI/ButtonHold.swift \
  Tests/BackForwardMenuViewTests.swift \
  -o "$TEST_DIR/back-forward-menu-tests"
"$TEST_DIR/back-forward-menu-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/back-forward-menu-tests" "$PESTO_TEST_KEEP/"
