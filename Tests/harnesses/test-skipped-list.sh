#!/bin/bash
# The import window's skipped list (SkippedList) off screen: a long list opens without building every row.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-skipped-list.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/BrandMark.swift Sources/Hash/UI/Windows/ButtonFace.swift Sources/Hash/UI/Windows/FlatButtons.swift \
  Sources/Hash/UI/Windows/DialogComponents.swift Sources/Hash/UI/Windows/AppDialog.swift Sources/Hash/UI/Windows/DialogClick.swift \
  Sources/Hash/UI/MenuPresses.swift Sources/Hash/UI/Settings/SettingsControls.swift Sources/Hash/UI/Settings/SettingsKit.swift \
  Sources/Hash/UI/Settings/SettingsPictureChoice.swift Sources/Hash/UI/Onboarding/SkippedList.swift \
  Tests/SkippedListTests.swift -o "$TEST_DIR/skipped-list-tests"
"$TEST_DIR/skipped-list-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/skipped-list-tests" "$HASH_TEST_KEEP/"
