#!/bin/bash
# The buttons Hash draws over a page: Chrome's bars, the permission card and the crashed page. No Chromium or visible window.
# HASH_DIALOG_SNAPSHOTS=<dir> writes a picture of each, dark and light.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-page-bars.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
# The page's own view without HashEngine: the file's first half hears of crashes from the engine.
sed -n '/^\/\/\/ The page shown where a crashed one was/,$p' Sources/Hash/UI/Windows/CrashedPageView.swift | sed '1i\
import AppKit
' > "$TEST_DIR/CrashedPageView.swift"
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" Sources/Hash/UI/Colors.swift Sources/Hash/UI/RoundedMask.swift Sources/Hash/UI/ReduceTransparency.swift Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Windows/FrameClock.swift Sources/Hash/UI/Windows/GlassGround.swift Sources/Hash/UI/BrandMark.swift Sources/Hash/UI/Windows/ButtonFace.swift Sources/Hash/UI/Windows/FlatButtons.swift \
  Sources/Hash/UI/Windows/DialogComponents.swift Sources/Hash/UI/Windows/AppDialog.swift Sources/Hash/UI/Windows/DialogClick.swift Sources/Hash/UI/Windows/PermissionPopover.swift \
  Sources/Hash/UI/SplitView/InfoBarStrip.swift "$TEST_DIR/CrashedPageView.swift" \
  Tests/PageBarsTests.swift -o "$TEST_DIR/page-bars-tests"
"$TEST_DIR/page-bars-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/page-bars-tests" "$HASH_TEST_KEEP/"
