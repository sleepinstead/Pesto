#!/bin/bash
# SiteIconLoader and the favicon cache against a site on 127.0.0.1; no Chromium or AppKit windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-site-icon-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  "${HASHCORE[@]}" \
  Sources/Hash/Services/SiteIconLoader.swift Sources/Hash/Services/FaviconCache.swift \
  Sources/Hash/Services/Persistence.swift Sources/Hash/Services/HashLog.swift Sources/Hash/Perf/Perf.swift \
  Tests/SiteIconLoaderTests.swift -o "$TEST_DIR/site-icon-tests"
# Each test in a data folder of its own: they all fetch from 127.0.0.1, and the cache keeps icons on disk.
for t in $("$TEST_DIR/site-icon-tests" --list); do HASH_DATA_DIR="$TEST_DIR/$t" "$TEST_DIR/site-icon-tests" "$t"; done
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/site-icon-tests" "$HASH_TEST_KEEP/"
