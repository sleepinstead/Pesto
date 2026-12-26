#!/bin/bash
# The pop-up lists (search, downloads, extensions) drawn off screen: Dia's sizes and colours, and they close under a dialog.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-list-popover.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/UI/Colors.swift Sources/Pesto/UI/RoundedMask.swift Sources/Pesto/UI/MenuPresses.swift Sources/Pesto/UI/CommandBar/FaviconMarks.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/BrandMark.swift \
  Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/GlassGround.swift Sources/Pesto/UI/Windows/ButtonFace.swift Sources/Pesto/UI/Windows/FlatButtons.swift \
  Sources/Pesto/UI/Windows/AddTiles.swift Sources/Pesto/UI/Windows/ListPopover.swift \
  Tests/ListPopoverTests.swift -o "$TEST_DIR/list-popover-tests"
"$TEST_DIR/list-popover-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/list-popover-tests" "$PESTO_TEST_KEEP/"
