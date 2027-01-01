#!/bin/bash
# The command bar's view drawn off screen, linked to the app as scripts/build.sh last built it (run that
# first). HASH_BAR_SNAPSHOTS=<folder> keeps the pictures.
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN="$PWD/build/existing/swiftpm/debug"
OBJECTS="$BIN/Hash.product/Objects.LinkFileList"
if [ ! -f "$OBJECTS" ]; then echo "Build the app first: scripts/build.sh" >&2; exit 1; fi
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-command-bar.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/swift-sdk-args.sh
# The app's own main steps aside for the test's.
grep -v 'Hash.build/App/main.swift.o\|Hash.build/main.swift.o' "$OBJECTS" > "$TEST_DIR/objects"
ENGINE="${HASH_ENGINE_FRAMEWORKS:-$PWD/vendor/engine}"
xcrun swiftc -swift-version 5 -parse-as-library -Onone -target arm64-apple-macos14 -module-name CommandBarViewTests \
  -I "$BIN/Modules" -I Sources/HashEngine/include -Xcc -fmodule-map-file="$BIN/HashEngine.build/module.modulemap" \
  Tests/CommandBarViewTests.swift @"$TEST_DIR/objects" \
  -F "$ENGINE" -Xlinker -weak_framework -Xlinker "Hash Chromium" -framework AppKit -framework JavaScriptCore \
  -Xlinker -rpath -Xlinker "$ENGINE" -o "$TEST_DIR/tests"
HASH_DATA_DIR="$TEST_DIR/data" HASH_TEST_PASTEBOARD="hash-bar-test-$$" "$TEST_DIR/tests"
