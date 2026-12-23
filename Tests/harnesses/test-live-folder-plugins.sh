#!/bin/bash
# Live folder plugins: the real PestoPluginHost (JavaScriptCore, sandboxed) and the bundled GitHub,
# GitLab, Jira and Azure DevOps providers, driven through LiveFolderPluginProcess with made-up session responses.
set -euo pipefail
cd "$(dirname "$0")/../.."
node Tests/github-checks.test.cjs
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-live-folder-plugins.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 Sources/PestoPluginHost/main.swift -framework JavaScriptCore -o "$TEST_DIR/PestoPluginHost"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  "${PESTOCORE[@]}" \
  Tests/LiveFolderPluginProcessTests.swift Tests/LiveFolderProviderTests.swift -o "$TEST_DIR/plugin-tests"
"$TEST_DIR/plugin-tests" "$TEST_DIR/PestoPluginHost"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/plugin-tests" "$PESTO_TEST_KEEP/"
