#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hash-extension-migration.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
BIN="build/existing/swiftpm/debug"
[ -d "$BIN" ] || BIN="build/swiftpm/debug"
python3 -c 'import json,sys
for entry in json.load(open(sys.argv[1])).values():
    if "object" in entry: print(entry["object"])' "$BIN/HashCore.build/output-file-map.json" >"$TEST_DIR/core.objects"
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name HashEngine \
  Tests/ExtensionStoreSupport/HashEngine.swift -o "$TEST_DIR/libHashEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libHashEngine.dylib \
  -emit-module-path "$TEST_DIR/HashEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${HASH_TEST_SWIFTC_FLAGS:-} \
  -I "$BIN/Modules" Sources/Hash/App/HashCoreExports.swift -Xlinker -filelist -Xlinker "$TEST_DIR/core.objects" \
  -I "$TEST_DIR" -L "$TEST_DIR" -lHashEngine -Xlinker -rpath -Xlinker @executable_path \
  Sources/Hash/Services/Import/ExtensionImporter.swift Sources/Hash/Services/ExtensionStore.swift Sources/Hash/Services/ExtensionStore+Containers.swift \
  Tests/ExtensionStoreSupport/AppServices.swift Tests/ExtensionStoreMigrationTests.swift \
  -o "$TEST_DIR/extension-migration-tests"
HASH_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/extension-migration-tests"
[ -z "${HASH_TEST_KEEP:-}" ] || cp "$TEST_DIR/extension-migration-tests" "$HASH_TEST_KEEP/"
