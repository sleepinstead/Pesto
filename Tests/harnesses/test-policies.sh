#!/bin/bash
# Decisions pulled out of the window controllers (extension clicks, DevTools toggle, feature flags).
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d /tmp/pesto-policy-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-pestocore.sh
extra_flags=${PESTO_TEST_SWIFTC_FLAGS:-}
read -r -a swift_flags <<< "-swift-version 5 -parse-as-library ${extra_flags//$'\n'/ }"
xcrun swiftc "${swift_flags[@]}" "${PESTOCORE[@]}" \
  Sources/Pesto/UI/Windows/ExtensionLaunch.swift Sources/Pesto/Services/DevToolsToggle.swift Sources/Pesto/App/FeatureFlags.swift \
  Sources/Pesto/App/AppDelegate+Handoff.swift Sources/Pesto/Services/Scheduler.swift \
  Sources/Pesto/UI/Windows/SidebarWheel.swift \
  Sources/Pesto/UI/Windows/PageContextMenuFocus.swift \
  Tests/PolicyTests.swift -o "$TEST_DIR/policy-tests"
"$TEST_DIR/policy-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/policy-tests" "$PESTO_TEST_KEEP/"
