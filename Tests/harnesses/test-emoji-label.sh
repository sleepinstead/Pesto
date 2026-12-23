#!/bin/bash
# A space's emoji label as macOS 27 draws it (clipped to its frame, its cell's text cut at the baseline): real AppKit pixels, no Chromium or window (bug-399).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-emoji-label.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Sources/Pesto/UI/Sidebar/List/EmojiLabel.swift Tests/EmojiLabelTests.swift \
  -o "$TEST_DIR/emoji-label-tests"
"$TEST_DIR/emoji-label-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/emoji-label-tests" "$PESTO_TEST_KEEP/"
