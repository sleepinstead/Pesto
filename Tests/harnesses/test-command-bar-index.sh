#!/bin/bash
# Persistent CommandBar SearchIndex reuse, slice invalidation, cached historyURLSet, and bounded top-K narrowing.
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-cmdbar-index.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
cat > "$TEST_DIR/HashEngineStub.swift" <<'EOF'
import Foundation
public enum HashEngineRuntime {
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
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  "$TEST_DIR/HashEngineStub.swift" -o "$TEST_DIR/libHashEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
source scripts/harness-hashcore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine -Xlinker -rpath -Xlinker "$TEST_DIR" \
  "${HASHCORE[@]}" Sources/Hash/Perf/Perf.swift \
  Sources/Hash/Services/Import/*.swift \
  Sources/Hash/Services/SidebarStore.swift Sources/Hash/Services/SidebarIntegrity.swift Sources/Hash/Services/Persistence.swift \
  Sources/Hash/Services/SettingsSyncService.swift Sources/Hash/Services/CloudSyncMirror.swift Sources/Hash/Services/CloudSyncTransport.swift Sources/Hash/Services/BundleDirectory.swift \
  Sources/Hash/Services/FaviconCache.swift Sources/Hash/Services/SafeStorage.swift Sources/Hash/App/EngineFramework.swift \
  Sources/Hash/Services/HashLog.swift Sources/Hash/Services/Scheduler.swift \
  Sources/Hash/App/AppComposition.swift Sources/Hash/App/FeatureFlags.swift \
  Sources/Hash/App/KeyBindings.swift Sources/Hash/Services/KeyboardLayoutCharacters.swift \
  Sources/Hash/Services/SearchSuggestions.swift Sources/Hash/Services/ChromiumHistory.swift \
  Sources/Hash/Services/SearchEngines.swift Sources/Hash/Services/SuggestionEngine.swift \
  "$TEST_DIR/ExtensionStoreStub.swift" \
  Tests/Support/ManualScheduler.swift Tests/CommandBarIndexTests.swift -o "$TEST_DIR/cmdbar-index-tests"
"$TEST_DIR/cmdbar-index-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/cmdbar-index-tests" "$HASH_TEST_KEEP/"
