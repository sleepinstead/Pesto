#!/bin/bash
# The buttons Pesto draws over a page: Chrome's bars, the permission card and the crashed page. No Chromium or visible window.
# PESTO_DIALOG_SNAPSHOTS=<dir> writes a picture of each, dark and light.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-page-bars.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
# The page's own view without PestoEngine: the file's first half hears of crashes from the engine.
sed -n '/^\/\/\/ The page shown where a crashed one was/,$p' Sources/Pesto/UI/Windows/CrashedPageView.swift | sed '1i\
import AppKit
' > "$TEST_DIR/CrashedPageView.swift"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" Sources/Pesto/UI/Colors.swift Sources/Pesto/UI/RoundedMask.swift Sources/Pesto/UI/ReduceTransparency.swift Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Windows/FrameClock.swift Sources/Pesto/UI/Windows/GlassGround.swift Sources/Pesto/UI/BrandMark.swift Sources/Pesto/UI/Windows/ButtonFace.swift Sources/Pesto/UI/Windows/FlatButtons.swift \
  Sources/Pesto/UI/Windows/DialogComponents.swift Sources/Pesto/UI/Windows/AppDialog.swift Sources/Pesto/UI/Windows/DialogClick.swift Sources/Pesto/UI/Windows/PermissionPopover.swift \
  Sources/Pesto/UI/SplitView/InfoBarStrip.swift "$TEST_DIR/CrashedPageView.swift" \
  Tests/PageBarsTests.swift -o "$TEST_DIR/page-bars-tests"
"$TEST_DIR/page-bars-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/page-bars-tests" "$PESTO_TEST_KEEP/"
