#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-settings-switches.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/BrandMark.swift Sources/Hash/UI/Windows/ButtonFace.swift Sources/Hash/UI/Windows/FlatButtons.swift \
  Sources/Hash/UI/Windows/DialogComponents.swift Sources/Hash/UI/Windows/AppDialog.swift Sources/Hash/UI/Windows/DialogClick.swift \
  Sources/Hash/UI/MenuPresses.swift Sources/Hash/UI/Settings/SettingsControls.swift Sources/Hash/UI/Settings/SettingsKit.swift \
  Sources/Hash/UI/Settings/SettingsPictureChoice.swift Sources/Hash/UI/SitePanelTiles.swift \
  Tests/SettingsSwitchesTests.swift -o "$TEST_DIR/settings-switches-tests"
"$TEST_DIR/settings-switches-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/settings-switches-tests" "$HASH_TEST_KEEP/"
