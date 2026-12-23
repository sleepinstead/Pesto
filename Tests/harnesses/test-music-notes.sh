#!/bin/bash
# Note tint: real sprite pixels at 1x and 2x, without Chromium or an on-screen window.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-music-notes.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  Packages/PestoCore/Sources/PestoCore/MusicNotes.swift Sources/Pesto/UI/Sidebar/MusicNotesView.swift \
  Tests/MusicNotesViewTests.swift -o "$TEST_DIR/music-notes-tests"
"$TEST_DIR/music-notes-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/music-notes-tests" "$PESTO_TEST_KEEP/"
