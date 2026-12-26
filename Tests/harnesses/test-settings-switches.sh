#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-settings-switches.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/UI/Colors.swift Sources/Pesto/UI/RoundedMask.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/GlassGround.swift Sources/Pesto/UI/BrandMark.swift Sources/Pesto/UI/Windows/ButtonFace.swift Sources/Pesto/UI/Windows/FlatButtons.swift \
  Sources/Pesto/UI/Windows/DialogComponents.swift Sources/Pesto/UI/Windows/AppDialog.swift Sources/Pesto/UI/Windows/DialogClick.swift \
  Sources/Pesto/UI/MenuPresses.swift Sources/Pesto/UI/Settings/SettingsControls.swift Sources/Pesto/UI/Settings/SettingsKit.swift \
  Sources/Pesto/UI/Settings/SettingsPictureChoice.swift Sources/Pesto/UI/SitePanelTiles.swift \
  Tests/SettingsSwitchesTests.swift -o "$TEST_DIR/settings-switches-tests"
"$TEST_DIR/settings-switches-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/settings-switches-tests" "$PESTO_TEST_KEEP/"
