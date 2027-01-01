#!/bin/bash
# The pop-up lists (search, downloads, extensions) drawn off screen: Dia's sizes and colours, and they close under a dialog.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-list-popover.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/MenuPresses.swift Sources/Hash/UI/CommandBar/FaviconMarks.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/BrandMark.swift \
  Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/Windows/ButtonFace.swift Sources/Hash/UI/Windows/FlatButtons.swift \
  Sources/Hash/UI/Windows/StickerArt.swift Sources/Hash/UI/Windows/AddTiles.swift Sources/Hash/UI/Windows/ListPopover.swift \
  Tests/ListPopoverTests.swift -o "$TEST_DIR/list-popover-tests"
"$TEST_DIR/list-popover-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/list-popover-tests" "$HASH_TEST_KEEP/"
