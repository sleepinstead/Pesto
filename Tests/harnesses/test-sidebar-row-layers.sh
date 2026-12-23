#!/bin/bash
# SidebarRowView lazy shadow/hairline/glowFade layers, CGPath caching, scroll short-circuit, and SidebarJumpPill arrow caching.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-sidebar-row-layers.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
# Compile SidebarColors and SidebarRowView directly from SidebarRowViews.swift without its unrelated row subclasses.
{
  sed -n '1,/^enum SidebarSymbols/ { /^enum SidebarSymbols/d; p; }' Sources/Pesto/UI/Sidebar/List/SidebarRowViews.swift
  sed -n '/^struct DropDecor: Equatable {/,/^private final class DropBadgeView:/ { /^private final class DropBadgeView:/d; p; }' Sources/Pesto/UI/Sidebar/List/SidebarRowViews.swift
} > "$TEST_DIR/SidebarRowViewSlice.swift"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" \
  Sources/Pesto/UI/ReduceMotion.swift \
  Sources/Pesto/UI/PointerHover.swift \
  Sources/Pesto/UI/Sidebar/List/SidebarJumpPill.swift \
  "$TEST_DIR/SidebarRowViewSlice.swift" \
  Tests/SidebarRowLayersTests.swift \
  -o "$TEST_DIR/sidebar-row-layers-tests"
"$TEST_DIR/sidebar-row-layers-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-row-layers-tests" "$PESTO_TEST_KEEP/"
