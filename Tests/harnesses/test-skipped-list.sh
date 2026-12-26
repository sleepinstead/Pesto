#!/bin/bash
# The import window's skipped list (SkippedList) off screen: a long list opens without building every row.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-skipped-list.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/UI/Colors.swift Sources/Pesto/UI/RoundedMask.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/GlassGround.swift Sources/Pesto/UI/BrandMark.swift Sources/Pesto/UI/Windows/ButtonFace.swift Sources/Pesto/UI/Windows/FlatButtons.swift \
  Sources/Pesto/UI/Windows/DialogComponents.swift Sources/Pesto/UI/Windows/AppDialog.swift Sources/Pesto/UI/Windows/DialogClick.swift \
  Sources/Pesto/UI/MenuPresses.swift Sources/Pesto/UI/Settings/SettingsControls.swift Sources/Pesto/UI/Settings/SettingsKit.swift \
  Sources/Pesto/UI/Settings/SettingsPictureChoice.swift Sources/Pesto/UI/Onboarding/SkippedList.swift \
  Tests/SkippedListTests.swift -o "$TEST_DIR/skipped-list-tests"
"$TEST_DIR/skipped-list-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/skipped-list-tests" "$PESTO_TEST_KEEP/"
