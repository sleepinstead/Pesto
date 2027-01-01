#!/bin/bash
# Slides that can be turned round on their way (UI/Glide.swift).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-glide-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" \
  Sources/Hash/UI/ReduceMotion.swift Sources/Hash/UI/Glide.swift Tests/GlideTests.swift \
  -o "$TEST_DIR/glide-tests"
"$TEST_DIR/glide-tests"
