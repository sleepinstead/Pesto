#!/bin/bash
# ⌘Z in the command bar undoes what was typed past its inline completion (bug-809): a real NSTextField off screen, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-field-typing-undo.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/TypingUndoSteps.swift Sources/Pesto/UI/CommandBar/FieldTypingUndo.swift Tests/FieldTypingUndoTests.swift \
  -o "$TEST_DIR/field-typing-undo-tests"
"$TEST_DIR/field-typing-undo-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/field-typing-undo-tests" "$PESTO_TEST_KEEP/"
