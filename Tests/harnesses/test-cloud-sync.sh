#!/bin/bash
# Settings ▸ Sync through CloudKit (bug-1670): CloudSyncMirror moving whole bundles between two Macs' mirror folders through
# the in-memory transport (no CloudKit, no entitlement). CloudKitSyncTransport is compiled with it, so the real
# transport keeps building without the CloudKit entitlement; nothing here creates one.
set -euo pipefail
cd "$(dirname "$0")/../.."

TEST_DIR="$(mktemp -d /tmp/pesto-cloud-sync-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT

source scripts/harness-pestocore.sh
extra_flags=${PESTO_TEST_SWIFTC_FLAGS:-}
read -r -a swift_flags <<< "-swift-version 5 -parse-as-library ${extra_flags//$'\n'/ }"
xcrun swiftc "${swift_flags[@]}" "${PESTOCORE[@]}" \
  Sources/Pesto/Services/CloudSyncTransport.swift \
  Sources/Pesto/Services/CloudSyncMirror.swift \
  \
  Tests/CloudSyncMirrorTests.swift \
  -o "$TEST_DIR/cloud-sync-tests"

# The wiring: SettingsSyncService keeping "Sync with iCloud" in the mirror, on a manual clock, rounds through the same
# in-memory zone (Tests/CloudSyncServiceTests.swift).
xcrun swiftc "${swift_flags[@]}" "${PESTOCORE[@]}" Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/Services/Import/*.swift \
  Sources/Pesto/Services/SidebarStore.swift Sources/Pesto/Services/SidebarIntegrity.swift Sources/Pesto/Services/Persistence.swift \
  Sources/Pesto/Services/SettingsSyncService.swift Sources/Pesto/Services/CloudSyncMirror.swift Sources/Pesto/Services/CloudSyncTransport.swift \
  Sources/Pesto/Services/BundleDirectory.swift \
  Sources/Pesto/Services/FaviconCache.swift Sources/Pesto/Services/SafeStorage.swift Sources/Pesto/App/EngineFramework.swift \
  Sources/Pesto/Services/PestoLog.swift Sources/Pesto/Services/Scheduler.swift \
  Sources/Pesto/App/AppComposition.swift Sources/Pesto/App/FeatureFlags.swift \
  Tests/Support/ManualScheduler.swift Tests/CloudSyncServiceTests.swift -o "$TEST_DIR/cloud-sync-service-tests"
"$TEST_DIR/cloud-sync-service-tests"
"$TEST_DIR/cloud-sync-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/cloud-sync-tests" "$TEST_DIR/cloud-sync-service-tests" "$PESTO_TEST_KEEP/"
