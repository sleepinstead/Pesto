#!/bin/bash
# SidebarRowView lazy shadow layer, CGPath caching, and SidebarJumpPill arrow caching.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-sidebar-row-layers.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
# Compile SidebarColors and SidebarRowView directly from SidebarRowViews.swift without its unrelated row subclasses.
{
  sed -n '1,/^enum SidebarSymbols/ { /^enum SidebarSymbols/d; p; }' Sources/Hash/UI/Sidebar/List/SidebarRowViews.swift
  sed -n '/^struct DropDecor: Equatable {/,/^private final class DropBadgeView:/ { /^private final class DropBadgeView:/d; p; }' Sources/Hash/UI/Sidebar/List/SidebarRowViews.swift
} > "$TEST_DIR/SidebarRowViewSlice.swift"
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" \
  Sources/Hash/UI/ReduceMotion.swift \
  Sources/Hash/UI/PointerHover.swift \
  Sources/Hash/UI/Sidebar/List/SidebarJumpPill.swift \
  "$TEST_DIR/SidebarRowViewSlice.swift" \
  Tests/SidebarRowLayersTests.swift \
  -o "$TEST_DIR/sidebar-row-layers-tests"
"$TEST_DIR/sidebar-row-layers-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-row-layers-tests" "$HASH_TEST_KEEP/"
