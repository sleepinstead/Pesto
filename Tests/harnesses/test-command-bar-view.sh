#!/bin/bash
# The command bar's view drawn off screen, linked to the app as scripts/build.sh last built it (run that
# first). PESTO_BAR_SNAPSHOTS=<folder> keeps the pictures.
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN="$PWD/build/existing/swiftpm/debug"
OBJECTS="$BIN/Pesto.product/Objects.LinkFileList"
if [ ! -f "$OBJECTS" ]; then echo "Build the app first: scripts/build.sh" >&2; exit 1; fi
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-command-bar.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/swift-sdk-args.sh
# The app's own main steps aside for the test's.
grep -v 'Pesto.build/App/main.swift.o\|Pesto.build/main.swift.o' "$OBJECTS" > "$TEST_DIR/objects"
ENGINE="${PESTO_ENGINE_FRAMEWORKS:-$PWD/vendor/engine}"
xcrun swiftc -swift-version 5 -parse-as-library -Onone -target arm64-apple-macos14 -module-name CommandBarViewTests \
  -I "$BIN/Modules" -I Sources/PestoEngine/include -Xcc -fmodule-map-file="$BIN/PestoEngine.build/module.modulemap" \
  Tests/CommandBarViewTests.swift @"$TEST_DIR/objects" \
  -F "$ENGINE" -Xlinker -weak_framework -Xlinker "Pesto Browser" -framework AppKit -framework JavaScriptCore \
  -Xlinker -rpath -Xlinker "$ENGINE" -o "$TEST_DIR/tests"
PESTO_DATA_DIR="$TEST_DIR/data" PESTO_TEST_PASTEBOARD="pesto-bar-test-$$" "$TEST_DIR/tests"
