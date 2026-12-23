#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pesto-extension-migration.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
BIN="build/existing/swiftpm/debug"
[ -d "$BIN" ] || BIN="build/swiftpm/debug"
python3 -c 'import json,sys
for entry in json.load(open(sys.argv[1])).values():
    if "object" in entry: print(entry["object"])' "$BIN/PestoCore.build/output-file-map.json" >"$TEST_DIR/core.objects"
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name PestoEngine \
  Tests/ExtensionStoreSupport/PestoEngine.swift -o "$TEST_DIR/libPestoEngine.dylib" -Xlinker -install_name -Xlinker @rpath/libPestoEngine.dylib \
  -emit-module-path "$TEST_DIR/PestoEngine.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${PESTO_TEST_SWIFTC_FLAGS:-} \
  -I "$BIN/Modules" Sources/Pesto/App/PestoCoreExports.swift -Xlinker -filelist -Xlinker "$TEST_DIR/core.objects" \
  -I "$TEST_DIR" -L "$TEST_DIR" -lPestoEngine -Xlinker -rpath -Xlinker @executable_path \
  Sources/Pesto/Services/Import/ExtensionImporter.swift Sources/Pesto/Services/ExtensionStore.swift Sources/Pesto/Services/ExtensionStore+Containers.swift \
  Tests/ExtensionStoreSupport/AppServices.swift Tests/ExtensionStoreMigrationTests.swift \
  -o "$TEST_DIR/extension-migration-tests"
PESTO_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/extension-migration-tests"
[ -z "${PESTO_TEST_KEEP:-}" ] || cp "$TEST_DIR/extension-migration-tests" "$PESTO_TEST_KEEP/"
