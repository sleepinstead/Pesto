#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp/}hash-dialog-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
# Carry the harness coverage and sanitizer modes through both compilers.
swift_flags=(-swift-version 5 -parse-as-library)
clang_flags=(-fobjc-arc)
for flag in ${HASH_TEST_SWIFTC_FLAGS:-}; do
  swift_flags+=("$flag")
  case "$flag" in
    -profile-generate) clang_flags+=(-fprofile-instr-generate) ;;
    -profile-coverage-mapping) clang_flags+=(-fcoverage-mapping) ;;
    -sanitize=*) clang_flags+=("-f${flag#-}") ;;
  esac
done
xcrun swiftc "${swift_flags[@]}" \
  "${HASHCORE[@]}" \
  Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/BrandMark.swift Sources/Hash/UI/MenuPresses.swift \
  Sources/Hash/UI/Windows/DialogComponents.swift Sources/Hash/UI/Windows/AppDialog.swift Sources/Hash/UI/Windows/DialogClick.swift Sources/Hash/UI/Windows/SpaceDialogs.swift \
  Sources/Hash/Services/Scheduler.swift Sources/Hash/Services/ExtensionInstallPrompts.swift Sources/Hash/Services/PasswordSavePrompts.swift Tests/Support/ManualScheduler.swift \
  Tests/DialogTests.swift -o "$TEST_DIR/dialog-tests"
"$TEST_DIR/dialog-tests"
xcrun clang++ -std=c++17 "${clang_flags[@]}" -Iengine/chromium -framework AppKit \
  engine/chromium/hash/page_dialog_sheet.mm Tests/PageDialogSheetTests.mm -o "$TEST_DIR/page-dialog-sheet-tests"
"$TEST_DIR/page-dialog-sheet-tests"
# The engine's sheet with Hash's card in place of its alert.
xcrun clang++ -std=c++17 "${clang_flags[@]}" -Iengine/chromium -c engine/chromium/hash/page_dialog_sheet.mm -o "$TEST_DIR/page_dialog_sheet.o"
xcrun swiftc "${swift_flags[@]}" -import-objc-header engine/chromium/hash/page_dialog_sheet.h \
  "${HASHCORE[@]}" \
  Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/BrandMark.swift \
  Sources/Hash/UI/Windows/DialogComponents.swift Sources/Hash/UI/Windows/AppDialog.swift Sources/Hash/UI/Windows/DialogClick.swift \
  Sources/Hash/UI/Windows/PageDialogs.swift Tests/PageDialogTests.swift "$TEST_DIR/page_dialog_sheet.o" -lc++ -o "$TEST_DIR/page-dialog-tests"
"$TEST_DIR/page-dialog-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/dialog-tests" "$TEST_DIR/page-dialog-sheet-tests" "$TEST_DIR/page-dialog-tests" "$HASH_TEST_KEEP/"
