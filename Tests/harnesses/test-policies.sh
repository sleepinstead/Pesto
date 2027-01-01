#!/bin/bash
# Decisions pulled out of the window controllers (extension clicks, DevTools toggle, feature flags).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/hash-policy-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-hashcore.sh
extra_flags=${HASH_TEST_SWIFTC_FLAGS:-}
read -r -a swift_flags <<< "-swift-version 5 -parse-as-library ${extra_flags//$'\n'/ }"
xcrun swiftc "${swift_flags[@]}" "${HASHCORE[@]}" \
  Sources/Hash/UI/Windows/ExtensionLaunch.swift Sources/Hash/Services/DevToolsToggle.swift Sources/Hash/App/FeatureFlags.swift \
  Sources/Hash/App/AppDelegate+Handoff.swift Sources/Hash/Services/Scheduler.swift \
  Sources/Hash/UI/Windows/SidebarWheel.swift \
  Sources/Hash/UI/Windows/PageContextMenuFocus.swift \
  Tests/PolicyTests.swift -o "$TEST_DIR/policy-tests"
"$TEST_DIR/policy-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/policy-tests" "$HASH_TEST_KEEP/"
