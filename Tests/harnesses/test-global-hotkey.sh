#!/bin/bash
# Pesto's global shortcut (Open Little Window from any app) with Chrome's global-shortcut handler installed after it
# (crash-global-hotkey-chrome-listener): real Carbon handlers and the event dispatcher, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-global-hotkey.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/KeyChord.swift \
  Packages/PestoCore/Sources/PestoCore/GlobalShortcut.swift \
  Sources/Pesto/Services/GlobalHotkey.swift \
  Sources/Pesto/Services/KeyboardLayoutCharacters.swift \
  Tests/GlobalHotkeyTests.swift \
  -o "$TEST_DIR/global-hotkey-tests"
"$TEST_DIR/global-hotkey-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/global-hotkey-tests" "$PESTO_TEST_KEEP/"
