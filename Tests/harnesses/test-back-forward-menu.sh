#!/bin/bash
# Right-click or hold Back or Forward (bug-416): the history menu's view and window off screen, and
# the button's hold. HASH_BACK_FORWARD_MENU_SNAPSHOT=<png> also draws the menu there.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-back-forward-menu-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Packages/HashCore/Sources/HashCore/BackForwardMenu.swift \
  Sources/Hash/UI/Sidebar/SidebarCreationMenu.swift \
  Sources/Hash/UI/BackForwardMenuView.swift \
  Sources/Hash/UI/ButtonHold.swift \
  Tests/BackForwardMenuViewTests.swift \
  -o "$TEST_DIR/back-forward-menu-tests"
"$TEST_DIR/back-forward-menu-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/back-forward-menu-tests" "$HASH_TEST_KEEP/"
