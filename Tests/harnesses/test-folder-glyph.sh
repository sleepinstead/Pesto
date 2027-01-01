#!/bin/bash
# Folder emblems: real AppKit layer projection and bitmap pixels, without Chromium or visible windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-folder-glyph.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
cp -R resources/fonts "$TEST_DIR/fonts"
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/UI/Sidebar/FolderSymbolImages.swift Sources/Hash/UI/Sidebar/FolderIconPickImages.swift \
  Sources/Hash/UI/Sidebar/List/FolderGlyphView.swift Tests/FolderGlyphTests.swift \
  -o "$TEST_DIR/folder-glyph-tests"
"$TEST_DIR/folder-glyph-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/folder-glyph-tests" "$HASH_TEST_KEEP/"
