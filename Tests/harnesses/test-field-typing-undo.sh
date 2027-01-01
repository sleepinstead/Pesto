#!/bin/bash
# ⌘Z in the command bar undoes what was typed past its inline completion (bug-809): a real NSTextField off screen, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-field-typing-undo.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  Packages/HashCore/Sources/HashCore/TypingUndoSteps.swift Sources/Hash/UI/CommandBar/FieldTypingUndo.swift Tests/FieldTypingUndoTests.swift \
  -o "$TEST_DIR/field-typing-undo-tests"
"$TEST_DIR/field-typing-undo-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/field-typing-undo-tests" "$HASH_TEST_KEEP/"
