#!/bin/bash
# KeyBindingRegistry's command list: built-in actions and the user's
# shortcuts, on a keybindings.json of its own (HASH_DATA_DIR). No window or Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-key-bindings.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/Perf/Perf.swift \
  Sources/Hash/App/KeyBindings.swift Sources/Hash/Services/KeyboardLayoutCharacters.swift \
  Sources/Hash/Services/Persistence.swift Sources/Hash/Services/HashLog.swift \
  Tests/KeyBindingsTests.swift -o "$TEST_DIR/key-binding-tests"
mkdir -p "$TEST_DIR/data"
HASH_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/key-binding-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/key-binding-tests" "$HASH_TEST_KEEP/"
