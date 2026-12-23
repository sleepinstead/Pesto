#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-extension-state.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} Sources/Pesto/Services/Import/ExtensionImporter.swift \
  Packages/PestoCore/Sources/PestoCore/ExtensionIcons.swift \
  Tests/ExtensionStateTests.swift -o "$TEST_DIR/extension-state-tests"
"$TEST_DIR/extension-state-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/extension-state-tests" "$PESTO_TEST_KEEP/"
