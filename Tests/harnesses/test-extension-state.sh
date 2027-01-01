#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-extension-state.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} Sources/Hash/Services/Import/ExtensionImporter.swift \
  Packages/HashCore/Sources/HashCore/ExtensionIcons.swift \
  Tests/ExtensionStateTests.swift -o "$TEST_DIR/extension-state-tests"
"$TEST_DIR/extension-state-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/extension-state-tests" "$HASH_TEST_KEEP/"
