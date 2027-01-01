#!/bin/bash
# Hash's global shortcut (Open Little Window from any app) with Chrome's global-shortcut handler installed after it
# (crash-global-hotkey-chrome-listener): real Carbon handlers and the event dispatcher, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-global-hotkey.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Packages/HashCore/Sources/HashCore/KeyChord.swift \
  Packages/HashCore/Sources/HashCore/GlobalShortcut.swift \
  Sources/Hash/Services/GlobalHotkey.swift \
  Sources/Hash/Services/KeyboardLayoutCharacters.swift \
  Tests/GlobalHotkeyTests.swift \
  -o "$TEST_DIR/global-hotkey-tests"
"$TEST_DIR/global-hotkey-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/global-hotkey-tests" "$HASH_TEST_KEEP/"
