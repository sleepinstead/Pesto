#!/bin/bash
# SiteIconLoader and the favicon cache against a site on 127.0.0.1; no Chromium or AppKit windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-site-icon-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" \
  Sources/Pesto/Services/SiteIconLoader.swift Sources/Pesto/Services/FaviconCache.swift \
  Sources/Pesto/Services/Persistence.swift Sources/Pesto/Services/PestoLog.swift Sources/Pesto/Perf/Perf.swift \
  Tests/SiteIconLoaderTests.swift -o "$TEST_DIR/site-icon-tests"
# Each test in a data folder of its own: they all fetch from 127.0.0.1, and the cache keeps icons on disk.
for t in $("$TEST_DIR/site-icon-tests" --list); do PESTO_DATA_DIR="$TEST_DIR/$t" "$TEST_DIR/site-icon-tests" "$t"; done
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/site-icon-tests" "$PESTO_TEST_KEEP/"
