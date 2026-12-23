#!/bin/bash
# Mutated copies of the importer fixtures through their parsers, under AddressSanitizer
# (Tests/FuzzTests.swift). PESTO_FUZZ_ITERATIONS (default 20000) and PESTO_FUZZ_SEED; a crash
# leaves its input in build/fuzz/crash-input.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/pesto-fuzz.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
mkdir -p build/fuzz
xcrun swiftc -swift-version 5 -parse-as-library -sanitize=address -g \
  Packages/PestoCore/Sources/PestoCore/*.swift Packages/PestoCore/Sources/PestoCore/Perf/*.swift Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/Services/Import/*.swift \
  Sources/Pesto/Services/SidebarStore.swift Sources/Pesto/Services/SidebarIntegrity.swift Sources/Pesto/Services/Persistence.swift \
  Sources/Pesto/Services/FaviconCache.swift \
  Sources/Pesto/Services/SafeStorage.swift Sources/Pesto/App/EngineFramework.swift Sources/Pesto/Services/PestoLog.swift Sources/Pesto/Services/Scheduler.swift \
  Tests/FuzzTests.swift -o "$TEST_DIR/fuzz"
PESTO_FUZZ_OUT="$PWD/build/fuzz" "$TEST_DIR/fuzz"
