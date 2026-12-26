#!/bin/bash
# Slides that can be turned round on their way (UI/Glide.swift).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-glide-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" \
  Sources/Pesto/UI/ReduceMotion.swift Sources/Pesto/UI/Glide.swift Tests/GlideTests.swift \
  -o "$TEST_DIR/glide-tests"
"$TEST_DIR/glide-tests"
