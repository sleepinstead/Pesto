#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp/}pesto-dialog-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
# Carry the harness coverage and sanitizer modes through both compilers.
swift_flags=(-swift-version 5 -parse-as-library)
clang_flags=(-fobjc-arc)
for flag in ${PESTO_TEST_SWIFTC_FLAGS:-}; do
  swift_flags+=("$flag")
  case "$flag" in
    -profile-generate) clang_flags+=(-fprofile-instr-generate) ;;
    -profile-coverage-mapping) clang_flags+=(-fcoverage-mapping) ;;
    -sanitize=*) clang_flags+=("-f${flag#-}") ;;
  esac
done
xcrun swiftc "${swift_flags[@]}" \
  "${PESTOCORE[@]}" \
  Sources/Pesto/UI/Colors.swift Sources/Pesto/UI/RoundedMask.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/GlassGround.swift Sources/Pesto/UI/BrandMark.swift Sources/Pesto/UI/MenuPresses.swift \
  Sources/Pesto/UI/Windows/DialogComponents.swift Sources/Pesto/UI/Windows/AppDialog.swift Sources/Pesto/UI/Windows/DialogClick.swift Sources/Pesto/UI/Windows/SpaceDialogs.swift \
  Sources/Pesto/Services/Scheduler.swift Sources/Pesto/Services/ExtensionInstallPrompts.swift Sources/Pesto/Services/PasswordSavePrompts.swift Tests/Support/ManualScheduler.swift \
  Tests/DialogTests.swift -o "$TEST_DIR/dialog-tests"
"$TEST_DIR/dialog-tests"
xcrun clang++ -std=c++17 "${clang_flags[@]}" -Iengine/chromium -framework AppKit \
  engine/chromium/pesto/page_dialog_sheet.mm Tests/PageDialogSheetTests.mm -o "$TEST_DIR/page-dialog-sheet-tests"
"$TEST_DIR/page-dialog-sheet-tests"
# The engine's sheet with Pesto's card in place of its alert.
xcrun clang++ -std=c++17 "${clang_flags[@]}" -Iengine/chromium -c engine/chromium/pesto/page_dialog_sheet.mm -o "$TEST_DIR/page_dialog_sheet.o"
xcrun swiftc "${swift_flags[@]}" -import-objc-header engine/chromium/pesto/page_dialog_sheet.h \
  "${PESTOCORE[@]}" \
  Sources/Pesto/UI/Colors.swift Sources/Pesto/UI/RoundedMask.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/GlassGround.swift Sources/Pesto/UI/BrandMark.swift \
  Sources/Pesto/UI/Windows/DialogComponents.swift Sources/Pesto/UI/Windows/AppDialog.swift Sources/Pesto/UI/Windows/DialogClick.swift \
  Sources/Pesto/UI/Windows/PageDialogs.swift Tests/PageDialogTests.swift "$TEST_DIR/page_dialog_sheet.o" -lc++ -o "$TEST_DIR/page-dialog-tests"
"$TEST_DIR/page-dialog-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/dialog-tests" "$TEST_DIR/page-dialog-sheet-tests" "$TEST_DIR/page-dialog-tests" "$PESTO_TEST_KEEP/"
