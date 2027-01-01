#!/bin/bash
# Mutated copies of the importer fixtures through their parsers, under AddressSanitizer
# (Tests/FuzzTests.swift). HASH_FUZZ_ITERATIONS (default 20000) and HASH_FUZZ_SEED; a crash
# leaves its input in build/fuzz/crash-input.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/hash-fuzz.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
mkdir -p build/fuzz
xcrun swiftc -swift-version 5 -parse-as-library -sanitize=address -g \
  Packages/HashCore/Sources/HashCore/*.swift Packages/HashCore/Sources/HashCore/Perf/*.swift Sources/Hash/Perf/Perf.swift \
  Sources/Hash/Services/Import/*.swift \
  Sources/Hash/Services/SidebarStore.swift Sources/Hash/Services/SidebarIntegrity.swift Sources/Hash/Services/Persistence.swift \
  Sources/Hash/Services/FaviconCache.swift \
  Sources/Hash/Services/SafeStorage.swift Sources/Hash/App/EngineFramework.swift Sources/Hash/Services/HashLog.swift Sources/Hash/Services/Scheduler.swift \
  Tests/FuzzTests.swift -o "$TEST_DIR/fuzz"
HASH_FUZZ_OUT="$PWD/build/fuzz" "$TEST_DIR/fuzz"
