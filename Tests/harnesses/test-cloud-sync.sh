#!/bin/bash
# Settings ▸ Sync through CloudKit (bug-1670): CloudSyncMirror moving whole bundles between two Macs' mirror folders through
# the in-memory transport (no CloudKit, no entitlement). CloudKitSyncTransport is compiled with it, so the real
# transport keeps building without the CloudKit entitlement; nothing here creates one.
set -euo pipefail
cd "$(dirname "$0")/../.."

TEST_DIR="$(mktemp -d /tmp/hash-cloud-sync-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT

source scripts/harness-hashcore.sh
extra_flags=${HASH_TEST_SWIFTC_FLAGS:-}
read -r -a swift_flags <<< "-swift-version 5 -parse-as-library ${extra_flags//$'\n'/ }"
xcrun swiftc "${swift_flags[@]}" "${HASHCORE[@]}" \
  Sources/Hash/Services/CloudSyncTransport.swift \
  Sources/Hash/Services/CloudSyncMirror.swift \
  \
  Tests/CloudSyncMirrorTests.swift \
  -o "$TEST_DIR/cloud-sync-tests"

# The wiring: SettingsSyncService keeping "Sync with iCloud" in the mirror, on a manual clock, rounds through the same
# in-memory zone (Tests/CloudSyncServiceTests.swift).
xcrun swiftc "${swift_flags[@]}" "${HASHCORE[@]}" Sources/Hash/Perf/Perf.swift \
  Sources/Hash/Services/Import/*.swift \
  Sources/Hash/Services/SidebarStore.swift Sources/Hash/Services/SidebarIntegrity.swift Sources/Hash/Services/Persistence.swift \
  Sources/Hash/Services/SettingsSyncService.swift Sources/Hash/Services/CloudSyncMirror.swift Sources/Hash/Services/CloudSyncTransport.swift \
  Sources/Hash/Services/BundleDirectory.swift \
  Sources/Hash/Services/FaviconCache.swift Sources/Hash/Services/SafeStorage.swift Sources/Hash/App/EngineFramework.swift \
  Sources/Hash/Services/HashLog.swift Sources/Hash/Services/Scheduler.swift \
  Sources/Hash/App/AppComposition.swift Sources/Hash/App/FeatureFlags.swift \
  Tests/Support/ManualScheduler.swift Tests/CloudSyncServiceTests.swift -o "$TEST_DIR/cloud-sync-service-tests"
"$TEST_DIR/cloud-sync-service-tests"
"$TEST_DIR/cloud-sync-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/cloud-sync-tests" "$TEST_DIR/cloud-sync-service-tests" "$HASH_TEST_KEEP/"
