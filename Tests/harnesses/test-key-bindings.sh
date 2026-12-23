#!/bin/bash
# KeyBindingRegistry's command list: built-in actions, live folder plugin commands and the user's
# shortcuts, on a keybindings.json of its own (PESTO_DATA_DIR). No window or Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-key-bindings.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/App/KeyBindings.swift Sources/Pesto/Services/KeyboardLayoutCharacters.swift \
  Sources/Pesto/Services/Persistence.swift Sources/Pesto/Services/PestoLog.swift \
  Tests/KeyBindingsTests.swift -o "$TEST_DIR/key-binding-tests"
mkdir -p "$TEST_DIR/data"
PESTO_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/key-binding-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/key-binding-tests" "$PESTO_TEST_KEEP/"
