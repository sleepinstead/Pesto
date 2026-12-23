#!/bin/bash
# Persistent CommandBar SearchIndex reuse, slice invalidation, cached historyURLSet, and bounded top-K narrowing.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-cmdbar-index.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
cat > "$TEST_DIR/PestoEngineStub.swift" <<'EOF'
import Foundation
public enum PestoEngineRuntime {
    nonisolated(unsafe) public static var stubHistoryRows: [[String: Any]] = []
    nonisolated(unsafe) public static var stubPreferences: [String: String] = [:]
    public static func loadState(ofProfile _: String?) -> Int { 0 }
    public static func preference(_ key: String, forProfile _: String?) -> String? { stubPreferences[key] }
    public static func setPreference(_ key: String, json: String, forProfile _: String?) -> Bool {
        stubPreferences[key] = json
        return true
    }
    public static func deleteHistoryURL(_: String, profilePath _: String?) -> Bool { true }
    public static func setExtensionEnabled(_: String, enabled _: Bool, profilePath _: String?) -> Bool { true }
    public static func searchHistory(_: String, profilePath _: String?, maxCount _: Int, completion: @escaping ([[String: Any]]) -> Void) {
        completion(stubHistoryRows)
    }
}
EOF
cat > "$TEST_DIR/ExtensionStoreStub.swift" <<'EOF'
import Foundation
final class ExtensionStore {
    struct Entry { let extensionID: String }
    struct Shares { func isShared(_: String) -> Bool { false } }
    static let shared = ExtensionStore()
    static let canShareData = false
    let shares = Shares()
    static func liveExtensionSettings(inProfile _: String) -> [String: Any]? { nil }
    func entries(inProfile _: String) -> [Entry] { [] }
    func setSharedOn(_: Entry, _: Bool) {}
}
EOF
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  "$TEST_DIR/PestoEngineStub.swift" -o "$TEST_DIR/libPestoEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
source scripts/harness-pestocore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine -Xlinker -rpath -Xlinker "$TEST_DIR" \
  "${PESTOCORE[@]}" Sources/Pesto/Perf/Perf.swift \
  Sources/Pesto/Services/Import/*.swift \
  Sources/Pesto/Services/SidebarStore.swift Sources/Pesto/Services/SidebarIntegrity.swift Sources/Pesto/Services/Persistence.swift \
  Sources/Pesto/Services/SettingsSyncService.swift Sources/Pesto/Services/CloudSyncMirror.swift Sources/Pesto/Services/CloudSyncTransport.swift Sources/Pesto/Services/BundleDirectory.swift \
  Tests/Support/LegacyLiveFolderResults.swift Sources/Pesto/Services/FaviconCache.swift Sources/Pesto/Services/SafeStorage.swift Sources/Pesto/App/EngineFramework.swift \
  Sources/Pesto/Services/PestoLog.swift Sources/Pesto/Services/Scheduler.swift \
  Sources/Pesto/App/AppComposition.swift Sources/Pesto/App/FeatureFlags.swift \
  Sources/Pesto/App/KeyBindings.swift Sources/Pesto/Services/KeyboardLayoutCharacters.swift \
  Sources/Pesto/Services/SearchSuggestions.swift Sources/Pesto/Services/ChromiumHistory.swift \
  Sources/Pesto/Services/SearchEngines.swift Sources/Pesto/Services/SuggestionEngine.swift \
  "$TEST_DIR/ExtensionStoreStub.swift" \
  Tests/Support/ManualScheduler.swift Tests/CommandBarIndexTests.swift -o "$TEST_DIR/cmdbar-index-tests"
"$TEST_DIR/cmdbar-index-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/cmdbar-index-tests" "$PESTO_TEST_KEEP/"
