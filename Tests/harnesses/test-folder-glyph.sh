#!/bin/bash
# Folder emblems: real AppKit layer projection and bitmap pixels, without Chromium or visible windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-folder-glyph.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
cp -R resources/fonts "$TEST_DIR/fonts"
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/UI/Sidebar/FolderSymbolImages.swift Sources/Pesto/UI/Sidebar/FolderIconPickImages.swift \
  Tests/Support/LiveFolderMarks.swift \
  Sources/Pesto/UI/Sidebar/List/FolderGlyphView.swift Tests/FolderGlyphTests.swift \
  -o "$TEST_DIR/folder-glyph-tests"
"$TEST_DIR/folder-glyph-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/folder-glyph-tests" "$PESTO_TEST_KEEP/"
